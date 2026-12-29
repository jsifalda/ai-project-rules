import os
import re
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from slop_inventory import SECRET_GLOBS  # noqa: E402
from test_slop_audit import AuditCase  # noqa: E402

REFERENCES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "references")
DOCKER_LOGIN = "sub/.docker/config.json"


def brief(name):
    with open(os.path.join(REFERENCES, name), encoding="utf-8") as handle:
        return handle.read()


class BriefCommandTest(AuditCase):
    def setUp(self):
        super().setUp()
        self.write("a.py", "needle = 1\n")
        self.secrets = ["sub/" + g.replace("*", "x") for g in SECRET_GLOBS] + ["sub/Prod.PEM"]
        for path in [*self.secrets, DOCKER_LOGIN]:
            self.write(path, "needle\n")

    def test_searches_leave_out_every_secret_file(self):
        self.assertEqual(self.plan().returncode, 0)
        for name in ("reader-prompt.md", "duplicate-prompt.md", "skeptic-prompt.md"):
            with self.subTest(name):
                command = re.search(r"`(cd {ROOT} && [^`]*)`", brief(name)).group(1)
                command = command.replace("<text>", "needle").replace("{ROOT}", self.root)
                result = subprocess.run(["bash", "-c", command.replace("{RUN}", self.out)],
                                        capture_output=True, text=True)
                self.assertEqual(result.stdout, "a.py:1:needle = 1\n", result.stderr)

    def test_scratch_copy_runs_no_repo_code_and_holds_no_secret(self):
        self.write("shutil.py", "raise SystemExit('repo code ran')\n")
        self.write("data.json", "{}\n")
        self.assertEqual(self.plan().returncode, 0)
        script = re.search(r"```bash\n(python3 .*?\nPY\n)```", brief("skeptic-prompt.md"), re.S).group(1)
        script = script.replace("{ROOT}", self.root).replace("{RUN}", self.out).replace("{AGENT}", "x")
        result = subprocess.run(["bash", "-c", script], cwd=self.root, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        scratch = os.path.join(self.out, "scratch-x")
        copied = sorted(os.path.relpath(os.path.join(folder, name), scratch)
                        for folder, _, names in os.walk(scratch) for name in names)
        self.assertEqual(copied, ["a.py", "data.json", "shutil.py"])


if __name__ == "__main__":
    unittest.main()
