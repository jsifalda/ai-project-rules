import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from datetime import datetime, timedelta, timezone

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SCRIPT_DIR)

import git_signals  # noqa: E402


SINCE = "2023-06-01"
BASE = datetime(2024, 1, 31, tzinfo=timezone.utc)


def days_ago(days):
    moment = BASE - timedelta(days=days)
    return moment.strftime("%Y-%m-%dT%H:%M:%S +0000")


class Repo:
    def __init__(self, path):
        self.path = path
        self.run("init", "-q")
        self.run("config", "user.name", "Test")
        self.run("config", "user.email", "test@example.invalid")
        self.run("config", "commit.gpgSign", "false")
        self.run("config", "tag.gpgSign", "false")

    def run(self, *args, env=None):
        full_env = {**os.environ, "GIT_CONFIG_NOSYSTEM": "1", **(env or {})}
        subprocess.run(["git", "-C", self.path, *args], check=True,
                       capture_output=True, env=full_env)

    def write(self, name, content):
        full = os.path.join(self.path, name)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8") as handle:
            handle.write(content)

    def commit(self, message, days=1):
        date = days_ago(days)
        self.run("add", "-A")
        self.run("commit", "-q", "--allow-empty", "-m", message,
                 env={"GIT_AUTHOR_DATE": date, "GIT_COMMITTER_DATE": date})


def run_cli(*argv, env=None):
    out, err = io.StringIO(), io.StringIO()
    saved = os.environ.copy()
    os.environ.update(env or {})
    try:
        with redirect_stdout(out), redirect_stderr(err):
            try:
                code = git_signals.main(list(argv))
            except SystemExit as exit_info:
                code = exit_info.code
    finally:
        os.environ.clear()
        os.environ.update(saved)
    return code, out.getvalue(), err.getvalue()


def run_json(*argv):
    code, out, _ = run_cli(*argv, "--format", "json")
    assert code == 0
    return json.loads(out)


class HotspotTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Repo(self.tmp.name)

    def hotspots(self, *extra):
        return run_json("hotspots", "--repo", self.tmp.name, "--since", SINCE, *extra)

    def test_score_ranking_and_metrics(self):
        flat = "a = 1\n" * 3
        nested = "def f():\n    if x:\n        y = 1\n\n\tz = 2\n"
        self.repo.write("flat.py", flat)
        self.repo.write("nested.py", nested)
        self.repo.commit("add", days=10)
        self.repo.write("nested.py", nested + "    q = 1\n")
        self.repo.commit("change", days=5)
        data = self.hotspots()
        self.assertEqual([r["file"] for r in data["hotspots"]], ["nested.py", "flat.py"])
        nested_row = data["hotspots"][0]
        self.assertEqual(nested_row["loc"], 5)
        self.assertEqual(nested_row["complexity"], 0 + 1 + 2 + 1 + 1)
        self.assertEqual(nested_row["commits"], 2)
        self.assertEqual(nested_row["score"], 10)
        self.assertEqual((nested_row["added"], nested_row["deleted"]), (6, 0))
        self.assertEqual(data["hotspots"][1]["score"], 0)

    def test_two_space_indent_counts(self):
        self.repo.write("two.js", "x\n  y\n  z\n")
        self.repo.commit("add", days=2)
        row = self.hotspots()["hotspots"][0]
        self.assertEqual((row["file"], row["complexity"], row["score"]), ("two.js", 1, 1))

    def test_deleted_file_excluded(self):
        self.repo.write("gone.py", "x = 1\n")
        self.repo.write("kept.py", "x = 1\n")
        self.repo.commit("add", days=3)
        os.remove(os.path.join(self.tmp.name, "gone.py"))
        self.repo.commit("remove", days=2)
        files = [r["file"] for r in self.hotspots()["hotspots"]]
        self.assertEqual(files, ["kept.py"])

    def test_rename_maps_to_new_path(self):
        body = "".join(f"line {n}\n" for n in range(20))
        self.repo.write("old/name.py", body)
        self.repo.commit("add", days=4)
        os.makedirs(os.path.join(self.tmp.name, "new"))
        self.repo.run("mv", "old/name.py", "new/name.py")
        self.repo.commit("move", days=3)
        files = [r["file"] for r in self.hotspots()["hotspots"]]
        self.assertEqual(files, ["new/name.py"])

    def test_non_ascii_and_quote_names(self):
        self.repo.write("caf\u00e9.md", "x\n")
        self.repo.write('q"uote.md', "x\n")
        self.repo.commit("add", days=2)
        files = sorted(r["file"] for r in self.hotspots()["hotspots"])
        self.assertEqual(files, ['caf\u00e9.md', 'q"uote.md'])

    def test_literal_arrow_filename(self):
        self.repo.write("a => b.md", "x\n")
        self.repo.commit("add", days=2)
        rows = self.hotspots()["hotspots"]
        self.assertEqual([r["file"] for r in rows], ["a => b.md"])
        self.assertEqual(rows[0]["commits"], 1)

    def test_rename_history_attributed_to_new_path(self):
        body = "".join(f"line {n}\n" for n in range(20))
        self.repo.write("old.py", body)
        self.repo.write("peer.py", "p = 0\n")
        self.repo.commit("add", days=6)
        self.repo.write("old.py", body + "more\n")
        self.repo.write("peer.py", "p = 1\n")
        self.repo.commit("edit", days=5)
        self.repo.run("mv", "old.py", "new.py")
        self.repo.commit("rename", days=4)
        self.repo.write("new.py", body + "more\nagain\n")
        self.repo.write("peer.py", "p = 2\n")
        self.repo.commit("edit new", days=3)
        data = self.hotspots("--min-shared", "2")
        rows = {r["file"]: r for r in data["hotspots"]}
        self.assertNotIn("old.py", rows)
        self.assertEqual(rows["new.py"]["commits"], 4)
        pair = data["coupling"][0]
        self.assertEqual((pair["file_a"], pair["file_b"], pair["shared"]),
                         ("new.py", "peer.py", 3))

    def rename_history(self):
        body = "".join(f"line {n}\n" for n in range(20))
        self.repo.write("old.py", body)
        self.repo.commit("add", days=5)
        self.repo.write("old.py", body + "x\n")
        self.repo.commit("edit old", days=4)
        self.repo.run("mv", "old.py", "new.py")
        self.repo.commit("rename", days=3)
        self.repo.write("new.py", body + "x\ny\n")
        self.repo.commit("edit new", days=2)

    def test_rename_detected_when_config_disables_renames(self):
        self.repo.run("config", "diff.renames", "false")
        self.rename_history()
        rows = {r["file"]: r for r in self.hotspots()["hotspots"]}
        self.assertNotIn("old.py", rows)
        self.assertEqual(rows["new.py"]["commits"], 4)

    def test_copy_does_not_steal_source_history(self):
        self.repo.run("config", "diff.renames", "copies")
        body = "".join(f"line {n}\n" for n in range(20))
        self.repo.write("src.py", body)
        self.repo.commit("add", days=5)
        self.repo.write("src.py", body + "x\n")
        self.repo.commit("edit", days=4)
        self.repo.write("copy.py", body + "x\n")
        self.repo.commit("copy", days=3)
        rows = {r["file"]: r for r in self.hotspots()["hotspots"]}
        self.assertEqual(rows["src.py"]["commits"], 2)
        self.assertEqual(rows["copy.py"]["commits"], 1)

    def test_top_truncation(self):
        for n in range(3):
            self.repo.write(f"f{n}.py", "a = 1\n")
        self.repo.commit("add", days=2)
        self.assertEqual(len(self.hotspots("--top", "2")["hotspots"]), 2)
        self.assertEqual(len(self.hotspots()["hotspots"]), 3)

    def test_json_keys_and_values(self):
        for n in range(3):
            self.repo.write("a.py", f"if x:\n    a = {n}\n")
            self.repo.write("b.py", f"b = {n}\n")
            self.repo.commit(f"pair {n}", days=5 - n)
        data = self.hotspots()
        self.assertEqual(set(data), {"command", "since", "exclude", "commits", "bulk_skipped",
                                     "hotspots", "coupling"})
        self.assertEqual((data["command"], data["since"], data["commits"]),
                         ("hotspots", SINCE, 3))
        self.assertEqual(data["exclude"], [])
        self.assertEqual(set(data["hotspots"][0]),
                         {"file", "commits", "added", "deleted", "loc", "complexity", "score"})
        self.assertEqual(set(data["coupling"][0]), {"file_a", "file_b", "shared", "degree"})
        self.assertEqual(data["hotspots"][0]["file"], "a.py")

    def test_subdirectory_repo_matches_root(self):
        self.repo.write("src/a.py", "if x:\n    a = 1\n")
        self.repo.commit("add", days=3)
        self.repo.write("src/a.py", "if x:\n    a = 2\n")
        self.repo.commit("edit", days=2)
        root = self.hotspots()
        sub = run_json("hotspots", "--repo", os.path.join(self.tmp.name, "src"),
                        "--since", SINCE)
        self.assertEqual(sub, root)
        self.assertEqual(root["hotspots"][0]["file"], "src/a.py")

    def test_binary_file_skipped(self):
        full = os.path.join(self.tmp.name, "blob.bin")
        with open(full, "wb") as handle:
            handle.write(b"\x00\x01\x02\xff")
        self.repo.write("text.py", "x = 1\n")
        self.repo.commit("add", days=2)
        files = [r["file"] for r in self.hotspots()["hotspots"]]
        self.assertEqual(files, ["text.py"])

    def make_coupled(self):
        for n in range(3):
            self.repo.write("a.py", f"a = {n}\n")
            self.repo.write("b.py", f"b = {n}\n")
            self.repo.commit(f"pair {n}", days=10 - n)
        self.repo.write("a.py", "a = 9\n")
        self.repo.commit("solo a", days=1)

    def test_coupling_shared_and_degree(self):
        self.make_coupled()
        pair = self.hotspots()["coupling"][0]
        self.assertEqual((pair["file_a"], pair["file_b"]), ("a.py", "b.py"))
        self.assertEqual(pair["shared"], 3)
        self.assertEqual(pair["degree"], 85.7)

    def test_coupling_ignores_binary_commits(self):
        full = os.path.join(self.tmp.name, "x.dat")
        for n in range(4):
            if n == 0:
                with open(full, "wb") as handle:
                    handle.write(b"\x00\x01")
            else:
                self.repo.write("x.dat", f"x = {n}\n")
            self.repo.write("b.py", f"b = {n}\n")
            self.repo.commit(f"pair {n}", days=10 - n)
        data = self.hotspots("--min-shared", "2")
        pair = data["coupling"][0]
        counts = {r["file"]: r["commits"] for r in data["hotspots"]}
        self.assertEqual(counts["x.dat"], 2)
        self.assertEqual(pair["shared"], 2)
        self.assertLessEqual(pair["degree"], 100)

    def test_min_shared_filter(self):
        self.make_coupled()
        self.assertEqual(self.hotspots("--min-shared", "4")["coupling"], [])

    def test_bulk_commit_skipped(self):
        for n in range(3):
            self.repo.write("a.py", f"a = {n}\n")
            self.repo.write("b.py", f"b = {n}\n")
            self.repo.write("c.py", f"c = {n}\n")
            self.repo.commit(f"trio {n}", days=10 - n)
        data = self.hotspots("--max-files", "2")
        self.assertEqual(data["coupling"], [])
        self.assertEqual(data["bulk_skipped"], 3)
        self.assertEqual(len(self.hotspots()["coupling"]), 3)

    def test_bulk_commit_left_out_of_degree(self):
        for n in range(4):
            self.repo.write("a.py", f"a = {n}\n")
            self.repo.write("b.py", f"b = {n}\n")
            if n == 0:
                self.repo.write("c.py", "c = 0\n")
            self.repo.commit(f"pair {n}", days=10 - n)
        data = self.hotspots("--max-files", "2", "--min-shared", "1")
        self.assertEqual(data["bulk_skipped"], 1)
        pair = data["coupling"][0]
        self.assertEqual((pair["file_a"], pair["file_b"]), ("a.py", "b.py"))
        self.assertEqual((pair["shared"], pair["degree"]), (3, 100.0))

    def test_old_commit_outside_window(self):
        self.repo.write("a.py", "a = 1\n")
        self.repo.commit("ancient", days=400)
        self.repo.write("a.py", "a = 2\n")
        self.repo.commit("recent", days=5)
        data = self.hotspots()
        self.assertEqual(data["commits"], 1)
        self.assertEqual(data["hotspots"][0]["commits"], 1)

    def test_markdown_escapes_pipe_in_cell(self):
        self.repo.write("a|b.py", "x = 1\n")
        self.repo.commit("add")
        code, out, _ = run_cli("hotspots", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(code, 0)
        self.assertIn("| 1 | a\\|b.py | 1 |", out)
        self.assertEqual(self.hotspots()["hotspots"][0]["file"], "a|b.py")

    def test_markdown_escapes_backslash_before_pipe(self):
        self.repo.write("a\\|b.py", "x = 1\n")
        self.repo.commit("add")
        code, out, _ = run_cli("hotspots", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(code, 0)
        self.assertIn("| 1 | a\\\\\\|b.py | 1 |", out)

    def make_excluded_tree(self):
        for n in range(3):
            self.repo.write("a.py", f"a = {n}\n")
            self.repo.write("archive/old.py", f"o = {n}\n")
            self.repo.write("debug.log", f"l = {n}\n")
            self.repo.commit(f"trio {n}", days=10 - n)

    def test_exclude_glob(self):
        self.make_excluded_tree()
        data = self.hotspots("--exclude", "*.log")
        self.assertEqual(sorted(r["file"] for r in data["hotspots"]), ["a.py", "archive/old.py"])
        self.assertEqual(data["exclude"], ["*.log"])

    def test_exclude_dir_prefix_and_coupling(self):
        self.make_excluded_tree()
        data = self.hotspots("--exclude", "archive/", "--exclude", "*.log")
        self.assertEqual([r["file"] for r in data["hotspots"]], ["a.py"])
        self.assertEqual(data["coupling"], [])
        self.assertEqual(data["exclude"], ["archive/", "*.log"])

    def test_exclude_reduces_commit_file_count_for_bulk(self):
        self.make_excluded_tree()
        self.assertEqual(self.hotspots("--max-files", "2")["bulk_skipped"], 3)
        data = self.hotspots("--max-files", "2", "--exclude", "archive/")
        self.assertEqual(data["bulk_skipped"], 0)
        self.assertEqual(len(data["coupling"]), 1)

    def test_exclude_markdown_header(self):
        self.make_excluded_tree()
        code, out, _ = run_cli("hotspots", "--repo", self.tmp.name, "--since", SINCE,
                               "--exclude", "archive/")
        self.assertEqual(code, 0)
        self.assertIn("excluding archive/", out.splitlines()[0])
        self.assertNotIn("archive/old.py", out)

    def test_markdown_output(self):
        self.repo.write("a.py", "if x:\n    y = 1\n")
        self.repo.commit("add")
        code, out, _ = run_cli("hotspots", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(code, 0)
        self.assertIn("| rank | file | commits | churn (+a/-d) | LOC | complexity | score |", out)
        self.assertIn("| file A | file B | shared | degree % |", out)
        self.assertIn("1 commits analyzed", out.splitlines()[0])


class PainTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.repo = Repo(self.tmp.name)

    def test_fix_and_revert_counts(self):
        self.repo.write("src/a.py", "a = 0\n")
        self.repo.write("README.md", "hi\n")
        self.repo.commit("add things", days=9)
        self.repo.write("src/a.py", "a = 1\n")
        self.repo.commit("Fix crash in a", days=8)
        self.repo.write("src/a.py", "a = 2\n")
        self.repo.commit("hotfix: a again", days=7)
        self.repo.write("src/a.py", "a = 3\n")
        self.repo.write("README.md", "hello\n")
        self.repo.commit('Revert "Fix crash in a"', days=6)
        self.repo.write("README.md", "prefix tweak\n")
        self.repo.commit("prefixes are fine", days=5)
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(data["totals"], {"fixes": 2, "reverts": 1})
        files = {r["file"]: r for r in data["files"]}
        self.assertEqual((files["src/a.py"]["fixes"], files["src/a.py"]["reverts"]), (2, 1))
        self.assertEqual(len(files["src/a.py"]["shas"]), 3)
        self.assertEqual((files["README.md"]["fixes"], files["README.md"]["reverts"]), (0, 1))
        dirs = {r["dir"]: r for r in data["directories"]}
        self.assertEqual((dirs["src"]["fixes"], dirs["src"]["reverts"]), (2, 1))
        self.assertEqual((dirs["."]["fixes"], dirs["."]["reverts"]), (0, 1))
        self.assertEqual(data["commits"], 5)

    def test_non_matching_subject_ignored(self):
        self.repo.write("a.py", "a = 1\n")
        self.repo.commit("add feature", days=2)
        self.repo.write("a.py", "a = 2\n")
        self.repo.commit("suffixed and prefix words", days=1)
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(data["totals"], {"fixes": 0, "reverts": 0})
        self.assertEqual(data["files"], [])

    def test_markdown_output(self):
        self.repo.write("a.py", "a = 1\n")
        self.repo.commit("fix a", days=1)
        code, out, _ = run_cli("pain", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(code, 0)
        self.assertIn("1 fixes, 0 reverts", out.splitlines()[0])
        self.assertIn("| file | fixes | reverts | sample shas |", out)
        self.assertIn("| dir | fixes | reverts |", out)


    def make_pain_history(self):
        self.repo.write("src/a.py", "a = 0\n")
        self.repo.write("archive/b.py", "b = 0\n")
        self.repo.commit("add things", days=9)
        self.repo.write("src/a.py", "a = 1\n")
        self.repo.write("archive/b.py", "b = 1\n")
        self.repo.commit("fix a|b", days=8)
        self.repo.write("src/a.py", "a = 2\n")
        self.repo.commit('Revert "fix a"', days=7)
        self.repo.write("archive/b.py", "b = 2\n")
        self.repo.commit("fix only archive", days=6)

    def test_commits_table_json_order_and_top(self):
        self.make_pain_history()
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE)
        rows = data["pain_commits"]
        self.assertEqual([(r["kind"], r["subject"], r["files"]) for r in rows],
                         [("fix", "fix only archive", 1), ("revert", 'Revert "fix a"', 1),
                          ("fix", "fix a|b", 2)])
        self.assertEqual(set(rows[0]), {"sha", "kind", "subject", "files"})
        self.assertEqual(len(rows[0]["sha"]), 7)
        self.assertEqual(data["commits"], 4)
        capped = run_json("pain", "--repo", self.tmp.name, "--since", SINCE, "--top", "2")
        self.assertEqual(capped["pain_commits"], rows[:2])

    def test_commits_table_markdown(self):
        self.make_pain_history()
        code, out, _ = run_cli("pain", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(code, 0)
        sha = run_json("pain", "--repo", self.tmp.name, "--since", SINCE)["pain_commits"][2]["sha"]
        self.assertIn("| sha | kind | subject | files |", out)
        self.assertIn(f"| {sha} | fix | fix a\\|b | 2 |", out)
        self.assertLess(out.index("| sha | kind"), out.index("| file | fixes"))

    def test_exclude_glob_and_dir_prefix(self):
        self.make_pain_history()
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE,
                        "--exclude", "archive/")
        self.assertEqual([r["file"] for r in data["files"]], ["src/a.py"])
        self.assertEqual([r["dir"] for r in data["directories"]], ["src"])
        self.assertEqual(data["totals"], {"fixes": 1, "reverts": 1})
        self.assertEqual([r["files"] for r in data["pain_commits"]], [1, 1])
        self.assertEqual(data["exclude"], ["archive/"])
        globbed = run_json("pain", "--repo", self.tmp.name, "--since", SINCE,
                           "--exclude", "*/b.py")
        self.assertEqual(globbed["files"], data["files"])

    def test_exclude_markdown_header(self):
        self.make_pain_history()
        code, out, _ = run_cli("pain", "--repo", self.tmp.name, "--since", SINCE,
                               "--exclude", "archive/")
        self.assertEqual(code, 0)
        self.assertIn("excluding archive/", out.splitlines()[0])
        self.assertNotIn("archive/b.py", out)

    def test_dir_aggregation_and_json_keys(self):
        self.repo.write("src/a.py", "a = 0\n")
        self.repo.write("src/b.py", "b = 0\n")
        self.repo.write("top.py", "t = 0\n")
        self.repo.commit("fix everything", days=3)
        self.repo.write("top.py", "t = 1\n")
        self.repo.commit("fix top", days=2)
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE)
        self.assertEqual(set(data), {"command", "since", "exclude", "commits",
                                     "totals", "pain_commits", "files", "directories"})
        self.assertEqual(set(data["files"][0]), {"file", "fixes", "reverts", "shas"})
        dirs = {r["dir"]: r for r in data["directories"]}
        self.assertEqual(dirs["src"], {"dir": "src", "fixes": 1, "reverts": 0})
        self.assertEqual(dirs["."], {"dir": ".", "fixes": 2, "reverts": 0})
        self.assertEqual(data["files"][0]["file"], "top.py")

    def test_top_truncation(self):
        for n in range(3):
            self.repo.write(f"f{n}.py", "a = 1\n")
        self.repo.commit("fix all", days=1)
        data = run_json("pain", "--repo", self.tmp.name, "--since", SINCE, "--top", "2")
        self.assertEqual(len(data["files"]), 2)
        self.assertEqual(len(data["directories"]), 1)

    def test_rename_history_attributed_to_new_path(self):
        body = "".join(f"line {n}\n" for n in range(20))
        self.repo.write("old.py", body)
        self.repo.commit("add", days=5)
        self.repo.write("old.py", body + "x\n")
        self.repo.commit("fix old", days=4)
        self.repo.run("mv", "old.py", "new.py")
        self.repo.commit("rename", days=3)
        self.repo.write("new.py", body + "x\ny\n")
        self.repo.commit("fix new", days=2)
        files = {r["file"]: r for r in run_json("pain", "--repo", self.tmp.name, "--since", SINCE)["files"]}
        self.assertEqual(files["new.py"]["fixes"], 2)
        self.assertNotIn("old.py", files)


class CliTests(unittest.TestCase):
    def test_git_failure_exits_1(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Repo(tmp)
            repo.write("a.py", "a = 1\n")
            repo.commit("add", days=1)
            sha = subprocess.run(["git", "-C", tmp, "rev-parse", "HEAD"], check=True,
                                 capture_output=True, text=True).stdout.strip()
            os.remove(os.path.join(tmp, ".git", "objects", sha[:2], sha[2:]))
            code, out, err = run_cli("hotspots", "--repo", tmp, "--since", SINCE)
        self.assertEqual(code, 1)
        self.assertEqual(out, "")
        self.assertTrue(err.startswith("error: "))
        self.assertEqual(len(err.strip().splitlines()), 1)

    def test_empty_window_exits_0(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Repo(tmp)
            repo.write("a.py", "a = 1\n")
            repo.commit("ancient", days=900)
            data = run_json("hotspots", "--repo", tmp, "--since", SINCE)
        self.assertEqual((data["commits"], data["hotspots"], data["coupling"]), (0, [], []))

    def test_no_commits_exits_0_for_both_subcommands(self):
        with tempfile.TemporaryDirectory() as tmp:
            Repo(tmp)
            hotspots = run_json("hotspots", "--repo", tmp, "--since", SINCE)
            pain = run_json("pain", "--repo", tmp, "--since", SINCE)
            md_codes = [run_cli(cmd, "--repo", tmp, "--since", SINCE)[0] for cmd in ("hotspots", "pain")]
        self.assertEqual((hotspots["commits"], hotspots["hotspots"], hotspots["coupling"]),
                         (0, [], []))
        self.assertEqual((pain["commits"], pain["files"], pain["directories"]), (0, [], []))
        self.assertEqual(md_codes, [0, 0])

    def test_non_repo_exits_2(self):
        with tempfile.TemporaryDirectory() as tmp:
            code, _, err = run_cli("hotspots", "--repo", tmp, "--since", SINCE)
        self.assertEqual(code, 2)
        self.assertEqual(len(err.strip().splitlines()), 1)

    def test_env_default_repo(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Repo(tmp)
            repo.write("a.py", "a = 1\n")
            repo.commit("add", days=1)
            code, out, _ = run_cli("hotspots", "--format", "json", "--since", SINCE,
                                   env={"GIT_SIGNALS_REPO": tmp})
        self.assertEqual(code, 0)
        self.assertEqual(json.loads(out)["hotspots"][0]["file"], "a.py")


if __name__ == "__main__":
    unittest.main()
