#!/usr/bin/env python3
"""Plan, check and merge a read-only slop audit. Stdlib only.

Usage: python3 slop_audit.py plan --root DIR --out RUN_DIR
       python3 slop_audit.py check --out RUN_DIR --stage read|verdict
       python3 slop_audit.py merge --out RUN_DIR
Exit 0 = clean, 1 = problems, 2 = bad input.
"""
import argparse
import os
import sys

sys.dont_write_bytecode = True

from slop_check import RISKS, check, load_run  # noqa: E402
from slop_inventory import InputError, plan, write_json  # noqa: E402

EXIT_CLEAN = 0
EXIT_PROBLEMS = 1
EXIT_BAD_INPUT = 2
DEFAULT_BATCH_LINES = 2000
STAGES = ("read", "verdict")
LISTED_BUG_VERDICTS = ("confirmed", "uncertain", "test-gap")
PERCENT_DECIMALS = 2
REPORT_FILE = "report.json"


def make_claims(findings, verdicts):
    claims = {}
    for uid, finding in findings.items():
        verdict = verdicts[uid]
        claim = {key: value for key, value in finding.items() if key != "kind"}
        for key in ("type", "start", "end", "replacement_lines"):
            if key in verdict and key in claim:
                claim[key] = verdict[key]
        claim.update(status=verdict["verdict"], risk=verdict["risk"], evidence=verdict["evidence"])
        claims[uid] = claim
    return claims


def link_partners(slop):
    partners = {uid: set(claim.get("with", [])) for uid, claim in slop.items()}
    for uid, claim in slop.items():
        for partner in claim.get("with", []):
            partners[partner].add(uid)
    return partners


def demote_broken_groups(slop, partners):
    changed = True
    while changed:
        changed = False
        for uid, claim in slop.items():
            if claim["status"] != "removable":
                continue
            broken = sorted(p for p in partners[uid] if slop[p]["status"] != "removable")
            if broken:
                claim["status"] = "uncertain"
                claim["reason"] = f"with partner {broken[0]} is {slop[broken[0]]['status']}"
                changed = True


def priority(claim):
    size = claim["end"] - claim["start"] + 1
    saves_nothing = size <= claim["replacement_lines"]
    return saves_nothing, RISKS.index(claim["risk"]), -size, claim["id"]


def assign_lines(slop, partners):
    owners = {}
    for claim in slop.values():
        claim["net_lines"] = 0
    for claim in sorted((c for c in slop.values() if c["status"] == "removable"), key=priority):
        taken_by, assigned = {}, 0
        for line in range(claim["start"], claim["end"] + 1):
            owner = owners.setdefault((claim["path"], line), claim["id"])
            if owner == claim["id"]:
                assigned += 1
            else:
                taken_by[owner] = taken_by.get(owner, 0) + 1
        if not assigned:
            claim["merged_into"] = max(taken_by, key=taken_by.get)
            if partners[claim["id"]]:
                written_back = sum(slop[owner]["replacement_lines"] for owner in taken_by)
                claim["net_lines"] = min(0, written_back - claim["replacement_lines"])
            continue
        claim["net_lines"] = assigned - claim["replacement_lines"]
        if claim["net_lines"] <= 0:
            claim["status"] = "tidy"
            if not partners[claim["id"]]:
                claim["net_lines"] = 0
                for line in range(claim["start"], claim["end"] + 1):
                    if owners[claim["path"], line] == claim["id"]:
                        del owners[claim["path"], line]


def make_totals(slop, source_lines):
    per_type, per_risk, per_type_and_risk = {}, {}, {}
    for claim in slop.values():
        net, kind, risk = claim["net_lines"], claim["type"], claim["risk"]
        if not net:
            continue
        per_type[kind] = per_type.get(kind, 0) + net
        per_risk[risk] = per_risk.get(risk, 0) + net
        row = per_type_and_risk.setdefault(kind, {})
        row[risk] = row.get(risk, 0) + net
    total = sum(per_type.values())
    return {"net_lines": total,
            "percent_of_source_lines": round(100 * total / source_lines, PERCENT_DECIMALS),
            "per_type": per_type, "per_risk": per_risk,
            "per_type_and_risk": per_type_and_risk}


def mark_possible_duplicates(bugs):
    groups, path, reach = [], None, 0
    for bug in sorted(bugs, key=lambda b: (b["path"], b["start"], b["id"])):
        if bug["path"] != path or bug["start"] > reach:
            groups.append([])
            path, reach = bug["path"], 0
        groups[-1].append(bug)
        reach = max(reach, bug["end"])
    for group in (g for g in groups if len(g) > 1):
        shared = min(bug["id"] for bug in group)
        for bug in group:
            bug["possible_duplicate_of"] = shared


def make_report(run, findings, verdicts):
    claims = make_claims(findings, verdicts)
    slop = {uid: c for uid, c in claims.items() if findings[uid]["kind"] == "slop"}
    partners = link_partners(slop)
    demote_broken_groups(slop, partners)
    assign_lines(slop, partners)
    bugs = {name: [c for uid, c in claims.items()
                   if findings[uid]["kind"] == "bug" and c["status"] == name]
            for name in LISTED_BUG_VERDICTS}
    for name in ("confirmed", "test-gap"):
        mark_possible_duplicates(bugs[name])
    source_lines = sum(record["lines"] for record in run["files"].values())
    if not source_lines:
        raise InputError("no file was read, so there is nothing to report")
    return {"totals": make_totals(slop, source_lines), "claims": list(slop.values()),
            "bugs": bugs,
            "skipped": {reason: len(paths) for reason, paths in run["skipped"].items()},
            "files_read": len(run["files"]), "lines_read": source_lines}


def print_report(report):
    totals = report["totals"]
    print(f"removable net lines: {totals['net_lines']} "
          f"({totals['percent_of_source_lines']}% of {report['lines_read']} source lines, "
          f"{report['files_read']} files)")
    for kind, row in sorted(totals["per_type_and_risk"].items()):
        split = ", ".join(f"{risk} {row[risk]}" for risk in RISKS if risk in row)
        print(f"  {kind}: {totals['per_type'][kind]} ({split})")
    for risk in RISKS:
        print(f"risk {risk}: {totals['per_risk'].get(risk, 0)}")
    print("bugs: " + ", ".join(f"{name} {len(bugs)}" for name, bugs in report["bugs"].items()))


def run_checks(out, stages):
    run = load_run(out)
    problems, findings, verdicts = check(run, stages)
    for problem in problems:
        print(problem)
    return run, problems, findings, verdicts


def positive_int(text):
    value = int(text)
    if value < 1:
        raise argparse.ArgumentTypeError("must be at least 1")
    return value


def parse_args(argv):
    parser = argparse.ArgumentParser(description="Read-only slop audit helper.")
    commands = parser.add_subparsers(dest="command", required=True)
    planner = commands.add_parser("plan")
    planner.add_argument("--root", default=".")
    planner.add_argument("--batch-lines", type=positive_int, default=DEFAULT_BATCH_LINES)
    planner.add_argument("--include", action="append", default=[])
    planner.add_argument("--exclude", action="append", default=[])
    checker = commands.add_parser("check")
    checker.add_argument("--stage", choices=STAGES, required=True)
    for command in (planner, checker, commands.add_parser("merge")):
        command.add_argument("--out", required=True)
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    try:
        if args.command == "plan":
            return plan(args.root, args.out, args.batch_lines, args.include, args.exclude)
        stages = STAGES if args.command == "merge" else (args.stage,)
        run, problems, findings, verdicts = run_checks(args.out, stages)
        if problems:
            return EXIT_PROBLEMS
        if args.command == "check":
            print(f"ok: {len(run['files'])} files, {len(findings)} claims, {len(verdicts)} verdicts")
        else:
            report = make_report(run, findings, verdicts)
            write_json(os.path.join(args.out, REPORT_FILE), report)
            print_report(report)
    except (InputError, OSError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return EXIT_BAD_INPUT
    return EXIT_CLEAN


if __name__ == "__main__":
    sys.exit(main())
