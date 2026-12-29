import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slop_audit.py")
OPEN_SPY = """
import runpy, sys
script, log = sys.argv[1], open(sys.argv[2], "w")
def hook(event, args):
    if event == "open" and isinstance(args[0], str) and args[0] != log.name:
        log.write(args[0] + "\\n")
sys.addaudithook(hook)
sys.argv = [script] + sys.argv[3:]
sys.path.insert(0, script.rsplit("/", 1)[0])
runpy.run_path(script, run_name="__main__")
"""


def source(count):
    return "".join(f"value_{n} = {n}\n" for n in range(1, count + 1))


class AuditCase(unittest.TestCase):
    def setUp(self):
        self.base = base = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, base)
        self.root = os.path.join(base, "repo")
        self.out = os.path.join(base, "run")
        self.spy_log = os.path.join(base, "opened.log")
        os.mkdir(self.root)

    def write(self, path, text, base=None):
        full = os.path.join(base or self.root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as handle:
            handle.write(text)

    def cli(self, *args, prefix=()):
        env = {**os.environ, "GIT_CEILING_DIRECTORIES": self.base,
               "PYTHONDONTWRITEBYTECODE": "1"}
        return subprocess.run([sys.executable, *(prefix or (SCRIPT,)), *args],
                              capture_output=True, text=True, env=env)

    def plan(self, *args, **kwargs):
        return self.cli("plan", "--root", self.root, "--out", self.out, *args, **kwargs)

    def load(self, name):
        with open(os.path.join(self.out, name), encoding="utf-8") as handle:
            return json.load(handle)


class PlanTest(AuditCase):
    def paths(self):
        return [f["path"] for f in self.load("inventory.json")["files"]]

    def test_folder_without_git_is_walked(self):
        self.write("src/a.py", source(3))
        self.write("Dockerfile", "FROM scratch\n")
        self.write("README.md", "# hi\n")
        result = self.plan()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.paths(), ["Dockerfile", "src/a.py"])
        self.assertIn("lines: 4\n", result.stdout)
        self.assertIn("skipped docs: 1", result.stdout)
        self.assertIn("ask first: no", result.stdout)

    def test_git_subfolder_lists_only_its_own_files_and_honours_ignore(self):
        self.write("outer.py", source(1))
        self.write("sub/kept.py", source(1))
        self.write("sub/ignored.py", source(1))
        self.write("sub/.gitignore", "ignored.py\n")
        subprocess.run(["git", "init", "-q", self.root], check=True)
        self.root = os.path.join(self.root, "sub")
        self.assertEqual(self.plan().returncode, 0)
        self.assertEqual(self.paths(), [".gitignore", "kept.py"])

    def test_every_skip_reason(self):
        self.write("a.py", source(1))
        for path, text in {"x.bin": "a\0b", "d.json": "{}", "c.yml": "a: 1",
                           "go.sum": "h", "node_modules/m.js": "x", "w.min.js": "x",
                           "long.js": "x" * 400, "g.py": "# @generated\n",
                           "e.py": "", "no.py": "x"}.items():
            self.write(path, text)
        os.symlink("a.py", os.path.join(self.root, "link.py"))
        self.assertEqual(self.plan("--exclude", "no.py").returncode, 0)
        skipped = self.load("inventory.json")["skipped"]
        self.assertEqual({k: sorted(v) for k, v in skipped.items()}, {
            "binary": ["x.bin"], "data": ["d.json"], "config": ["c.yml"],
            "lockfile": ["go.sum"], "vendored": ["node_modules/m.js"],
            "minified": ["long.js", "w.min.js"], "generated": ["g.py"],
            "empty": ["e.py"], "excluded": ["no.py"], "symlink": ["link.py"]})

    def test_secret_files_are_never_opened_even_when_included(self):
        self.write("a.py", source(1))
        secrets = [".env.local", "credentials.py", "id_rsa", "prod.env", "secrets.yaml", "server.key"]
        for path in secrets:
            self.write(path, "hidden\n")
        result = self.plan("--include", "*", prefix=("-c", OPEN_SPY, SCRIPT, self.spy_log))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.paths(), ["a.py"])
        self.assertEqual(self.load("inventory.json")["skipped"]["env-or-secret"], secrets)
        with open(self.spy_log, encoding="utf-8") as handle:
            opened = {os.path.basename(line.strip()) for line in handle}
        self.assertIn("a.py", opened)
        self.assertFalse(opened.intersection(secrets))

    def test_include_brings_back_a_skipped_kind(self):
        self.write("notes.md", "# hi\n")
        self.assertEqual(self.plan().returncode, 1)
        self.assertEqual(self.plan("--include", "*.md").returncode, 0)
        self.assertEqual(self.paths(), ["notes.md"])

    def test_run_folder_inside_root_is_refused_through_a_symlink(self):
        self.write("a.py", source(1))
        alias = self.out + "-alias"
        os.symlink(self.root, alias)
        self.out = os.path.join(alias, "run")
        self.assertEqual(self.plan().returncode, 2)
        self.assertEqual(os.listdir(self.root), ["a.py"])

    def test_existing_inventory_is_not_overwritten(self):
        self.write("a.py", source(1))
        self.assertEqual(self.plan().returncode, 0)
        self.assertEqual(self.plan().returncode, 2)

    def test_long_file_is_split_and_agents_are_estimated(self):
        self.write("big.py", source(25))
        result = self.plan("--batch-lines", "1")
        self.assertIn("agents: 39 (readers 25, duplicate pass 1, skeptics 13)", result.stdout)
        self.assertIn("tokens: 2732000 (est.)", result.stdout)
        self.assertIn("ask first: yes", result.stdout)
        self.assertEqual(self.load("batches/batch-002.json")["entries"],
                         [{"path": "big.py", "start": 2, "end": 2}])


if __name__ == "__main__":
    unittest.main()
