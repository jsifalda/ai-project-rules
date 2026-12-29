import json
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from test_slop_audit import AuditCase, source  # noqa: E402


def slop(uid, start, end, path="a.py", replacement_lines=0, **extra):
    return {"kind": "slop", "id": uid, "type": "dead-code", "path": path, "start": start,
            "end": end, "replacement_lines": replacement_lines, "claim": "c", **extra}


def bug(uid, start, end, path="a.py"):
    return {"kind": "bug", "id": uid, "path": path, "start": start, "end": end, "claim": "c"}


def verdict(uid, value="removable", risk="low", **extra):
    return {"id": uid, "verdict": value, "risk": risk, "evidence": "e", **extra}


RECEIPT = {"kind": "read", "batch": "batch-001", "path": "a.py", "lines": 20}


class RunCase(AuditCase):
    def setUp(self):
        super().setUp()
        self.write("a.py", source(20))
        self.assertEqual(self.plan().returncode, 0)

    def lines(self, name, items):
        text = "".join((i if isinstance(i, str) else json.dumps(i)) + "\n" for i in items)
        self.write(name, text, base=self.out)

    def submit(self, findings, verdicts=(), receipts=(RECEIPT,)):
        self.lines("findings/r.jsonl", [*receipts, *findings])
        self.lines("verdicts/s.jsonl", verdicts)

    def check(self, stage):
        return self.cli("check", "--out", self.out, "--stage", stage)

    def assert_problem(self, stage, text):
        result = self.check(stage)
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(text, result.stdout)

    def merge(self):
        result = self.cli("merge", "--out", self.out)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        report = self.load("report.json")
        return report, {c["id"]: c for c in report["claims"]}


class CheckTest(RunCase):
    def test_complete_run_is_clean_with_absolute_and_dotted_paths(self):
        self.submit([slop("S1", 1, 2, path=os.path.join(self.root, "a.py")),
                     slop("S2", 3, 4, path="./a.py")], [verdict("S1"), verdict("S2")])
        for stage in ("read", "verdict"):
            result = self.check(stage)
            self.assertEqual(result.returncode, 0, result.stdout)
            self.assertTrue(result.stdout.startswith("ok: 1 files, 2 claims"), result.stdout)

    def test_wrong_line_count(self):
        self.submit([], receipts=[{**RECEIPT, "lines": 19}])
        self.assert_problem("read", "batch-001 a.py: receipt does not match")

    def test_missing_receipt(self):
        self.submit([], receipts=[])
        self.assert_problem("read", "batch-001 a.py: no read receipt")

    def test_split_file_needs_the_exact_range(self):
        self.out += "-split"
        self.assertEqual(self.plan("--batch-lines", "12").returncode, 0)
        first = {"kind": "read", "batch": "batch-001", "path": "a.py", "start": 1, "end": 12}
        second = {**first, "batch": "batch-002", "start": 13, "end": 19}
        self.submit([], receipts=[first, second])
        self.assert_problem("read", "batch-002 a.py: receipt does not match start=13 end=20")
        self.submit([], receipts=[first, {**second, "end": 20}])
        self.assertEqual(self.check("read").returncode, 0)

    def test_missing_verdict(self):
        self.submit([slop("S1", 1, 2)])
        self.assert_problem("verdict", "no verdict for S1")

    def test_bad_findings_are_reported(self):
        cases = {
            "duplicate finding id S1": [slop("S1", 1, 2), slop("S1", 3, 4)],
            "findings/r.jsonl:2: malformed JSON line": ["{nope"],
            "unknown kind 'guess'": [{"kind": "guess"}],
            "missing required field claim": [{**slop("S1", 1, 2), "claim": ""}],
            "path not in inventory: b.py": [slop("S1", 1, 2, path="b.py")],
            "range 5-21 is outside": [slop("S1", 5, 21)],
            "range 5-4 is outside": [slop("S1", 5, 4)],
        }
        for text, findings in cases.items():
            with self.subTest(text):
                self.submit(findings)
                self.assert_problem("read", text)

    def test_bad_verdicts_are_reported(self):
        cases = {
            "verdict 'confirmed' not allowed": [verdict("S1", "confirmed")],
            "second verdict for S1": [verdict("S1"), verdict("S1")],
            "verdict for unknown id S9": [verdict("S1"), verdict("S9")],
            "range 1-99 is outside": [verdict("S1", end=99)],
        }
        for text, verdicts in cases.items():
            with self.subTest(text):
                self.submit([slop("S1", 1, 2)], verdicts)
                self.assert_problem("verdict", text)
        self.submit([slop("S1", 1, 2, **{"with": ["S9"]})], [verdict("S1")])
        self.assert_problem("verdict", "unknown id in with: S9")

    def test_changed_and_removed_source_files_are_reported_and_new_ones_ignored(self):
        self.submit([])
        self.write("new.py", source(1))
        self.assertEqual(self.check("read").returncode, 0)
        self.write("a.py", source(21))
        self.assert_problem("read", "source file changed since plan: a.py")
        os.remove(os.path.join(self.root, "a.py"))
        self.assert_problem("read", "source file disappeared since plan: a.py")
        os.symlink(os.path.join(self.root, "new.py"), os.path.join(self.root, "a.py"))
        self.assert_problem("read", "source file disappeared since plan: a.py")

    def test_missing_inventory_is_bad_input(self):
        self.out += "-absent"
        self.assertEqual(self.check("read").returncode, 2)


class MergeTest(RunCase):
    def test_merge_refuses_on_problems(self):
        self.submit([slop("S1", 1, 2)], [verdict("S1")], receipts=[])
        result = self.cli("merge", "--out", self.out)
        self.assertEqual(result.returncode, 1)
        self.assertIn("no read receipt", result.stdout)
        self.assertFalse(os.path.exists(os.path.join(self.out, "report.json")))

    def test_overlap_is_counted_once_and_highest_risk_wins(self):
        self.submit([slop("S1", 1, 10), slop("S2", 6, 12), slop("S3", 2, 4)],
                    [verdict("S1"), verdict("S2", risk="high"), verdict("S3")])
        report, claims = self.merge()
        self.assertEqual({i: c["net_lines"] for i, c in claims.items()},
                         {"S1": 5, "S2": 7, "S3": 0})
        self.assertEqual(claims["S3"]["merged_into"], "S1")
        self.assertEqual(report["totals"]["net_lines"], 12)
        self.assertEqual(report["totals"]["percent_of_source_lines"], 60.0)
        self.assertEqual(report["totals"]["per_type_and_risk"], {"dead-code": {"high": 7, "low": 5}})

    def test_replacement_lines_corrections_and_tidy(self):
        self.submit([slop("S1", 1, 10, replacement_lines=3), slop("S2", 12, 13, replacement_lines=2),
                     slop("S3", 15, 20)],
                    [verdict("S1"), verdict("S2"), verdict("S3", start=18, replacement_lines=1)])
        report, claims = self.merge()
        self.assertEqual([claims[i]["net_lines"] for i in ("S1", "S2", "S3")], [7, 0, 2])
        self.assertEqual(claims["S2"]["status"], "tidy")
        self.assertEqual(report["totals"]["net_lines"], 9)

    def test_lines_that_grow_lower_the_total(self):
        self.submit([slop("S1", 1, 6, **{"with": ["S2"]}), slop("S2", 8, 8, replacement_lines=2)],
                    [verdict("S1"), verdict("S2")])
        report, claims = self.merge()
        self.assertEqual((claims["S2"]["status"], claims["S2"]["net_lines"]), ("tidy", -1))
        self.assertEqual(report["totals"]["net_lines"], 5)

    def test_unlinked_growth_does_not_lower_the_total(self):
        self.submit([slop("S1", 1, 6), slop("S2", 8, 8, replacement_lines=2)],
                    [verdict("S1"), verdict("S2")])
        self.assertEqual(self.merge()[0]["totals"]["net_lines"], 6)

    def test_rewrite_does_not_hide_a_deletion_of_the_same_lines(self):
        self.submit([slop("S1", 1, 5, replacement_lines=5), slop("S2", 1, 5)],
                    [verdict("S1", risk="high"), verdict("S2")])
        report, claims = self.merge()
        self.assertEqual(claims["S1"]["merged_into"], "S2")
        self.assertEqual(report["totals"]["net_lines"], 5)

    def test_merged_linked_claim_keeps_its_extra_replacement_cost(self):
        linked = [slop("S2", 2, 2, replacement_lines=4, **{"with": ["S3"]}), slop("S3", 12, 14)]
        verdicts = [verdict("S1"), verdict("S2"), verdict("S3")]
        self.submit([slop("S1", 1, 10), *linked], verdicts)
        report, claims = self.merge()
        self.assertEqual((claims["S2"]["merged_into"], claims["S2"]["net_lines"]), ("S1", -4))
        self.assertEqual(report["totals"]["net_lines"], 9)
        self.submit([slop("S1", 1, 10, replacement_lines=4), *linked], verdicts)
        self.assertEqual(self.merge()[0]["totals"]["net_lines"], 9)

    def test_unlinked_tidy_claim_releases_its_lines(self):
        self.submit([slop("S1", 1, 10), slop("S2", 6, 15, replacement_lines=8), slop("S3", 11, 15)],
                    [verdict("S1", risk="high"), verdict("S2", risk="high"), verdict("S3")])
        report, claims = self.merge()
        self.assertEqual([claims[i]["net_lines"] for i in ("S1", "S2", "S3")], [10, 0, 5])
        self.assertEqual(claims["S2"]["status"], "tidy")
        self.assertEqual(report["totals"]["net_lines"], 15)

    def test_link_named_only_by_the_needed_claim_still_binds(self):
        self.submit([slop("S1", 1, 2), slop("S2", 3, 4, **{"with": ["S1"]})],
                    [verdict("S1"), verdict("S2", "needed")])
        self.assertEqual(self.merge()[1]["S1"]["status"], "uncertain")

    def test_partial_range_is_not_a_whole_file_receipt(self):
        self.submit([], receipts=[{**RECEIPT, "start": 1, "end": 1}])
        self.assert_problem("read", "receipt does not match")

    def test_missing_batch_file_is_bad_input(self):
        self.submit([])
        os.remove(os.path.join(self.out, "batches", "batch-001.json"))
        self.assertEqual(self.check("read").returncode, 2)

    def test_batch_that_lost_a_file_is_reported(self):
        self.submit([])
        self.lines("batches/batch-001.json", [{"id": "batch-001", "entries": []}])
        self.assert_problem("read", "batch-001 a.py: missing from the batch file")

    def test_verdict_can_correct_the_type(self):
        self.submit([slop("S1", 1, 4)], [verdict("S1", type="duplicate-test")])
        self.assertEqual(self.merge()[0]["totals"]["per_type"], {"duplicate-test": 4})
        self.submit([slop("S1", 1, 4)], [verdict("S1", type="Bad Key")])
        self.assert_problem("verdict", "type is not a kebab-case key")

    def test_with_chain_falls_to_uncertain(self):
        self.submit([slop("S1", 1, 2, **{"with": ["S2"]}), slop("S2", 3, 4, **{"with": ["S3"]}),
                     slop("S3", 5, 6), slop("S4", 7, 8)],
                    [verdict("S1"), verdict("S2"), verdict("S3", "needed"), verdict("S4")])
        report, claims = self.merge()
        self.assertEqual([claims[i]["status"] for i in ("S1", "S2", "S3", "S4")],
                         ["uncertain", "uncertain", "needed", "removable"])
        self.assertEqual(claims["S1"]["reason"], "with partner S2 is uncertain")
        self.assertEqual(report["totals"]["net_lines"], 2)

    def test_bugs_are_listed_apart_with_possible_duplicates(self):
        self.submit([bug("B1", 1, 5), bug("B2", 4, 8), bug("B3", 10, 11), bug("B4", 12, 13),
                     bug("B5", 1, 2), bug("B6", 1, 2)],
                    [verdict("B1", "confirmed"), verdict("B2", "confirmed"),
                     verdict("B3", "confirmed"), verdict("B4", "test-gap"),
                     verdict("B5", "uncertain"), verdict("B6", "rejected")])
        report, _ = self.merge()
        bugs = report["bugs"]
        self.assertEqual({k: [b["id"] for b in v] for k, v in bugs.items()},
                         {"confirmed": ["B1", "B2", "B3"], "uncertain": ["B5"], "test-gap": ["B4"]})
        self.assertEqual([b.get("possible_duplicate_of") for b in bugs["confirmed"]],
                         ["B1", "B1", None])

    def test_equal_line_numbers_in_two_files_are_kept_apart(self):
        self.write("b.py", source(20))
        self.out += "-two"
        self.assertEqual(self.plan().returncode, 0)
        self.submit([slop("S1", 1, 5), slop("S2", 1, 5, path="b.py"),
                     bug("B1", 8, 9), bug("B2", 8, 9, path="b.py")],
                    [verdict("S1"), verdict("S2"),
                     verdict("B1", "confirmed"), verdict("B2", "confirmed")],
                    receipts=[RECEIPT, {**RECEIPT, "path": "b.py"}])
        report, claims = self.merge()
        self.assertEqual([claims[i]["net_lines"] for i in ("S1", "S2")], [5, 5])
        self.assertEqual(report["totals"]["net_lines"], 10)
        self.assertEqual([b.get("possible_duplicate_of") for b in report["bugs"]["confirmed"]],
                         [None, None])


if __name__ == "__main__":
    unittest.main()
