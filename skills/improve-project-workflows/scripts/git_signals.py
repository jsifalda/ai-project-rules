#!/usr/bin/env python3
"""Git history signals: hotspots (churn x complexity, change coupling) and bug-fix pain."""
import argparse
import fnmatch
import itertools
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict

PAIN_WORDS = re.compile(r"\b(revert|reverts|reverted|fix|fixes|fixed|hotfix|bugfix)\b", re.IGNORECASE)
REVERT_WORDS = re.compile(r"\b(revert|reverts|reverted)\b", re.IGNORECASE)


def fail(message, code=1):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(code)


def git(repo, *args):
    result = subprocess.run(["git", "-C", repo, *args], capture_output=True, check=False)
    if result.returncode != 0:
        lines = result.stderr.decode("utf-8", errors="replace").strip().splitlines()
        fail(lines[0] if lines else f"git {args[0]} failed")
    return result.stdout


def resolve_repo(repo):
    probe = subprocess.run(["git", "-C", repo, "rev-parse", "--is-inside-work-tree"],
                           capture_output=True, check=False)
    if probe.returncode != 0 or probe.stdout.strip() != b"true":
        fail(f"not a git work tree: {repo}", 2)
    return git(repo, "rev-parse", "--show-toplevel").decode("utf-8", errors="replace").rstrip("\n")


def parse_log(raw):
    commits = []
    aliases = {}
    tokens = raw.split("\0")
    pos = 0
    while pos < len(tokens):
        token = tokens[pos]
        pos += 1
        if token.startswith("\x1e"):
            sha, _, subject = token[1:].partition("\x1f")
            commits.append({"sha": sha, "subject": subject, "files": []})
            continue
        parts = token.lstrip("\n").split("\t", 2)
        if len(parts) != 3 or not commits:
            continue
        added, deleted, path = parts
        if path == "":
            old, new = tokens[pos], tokens[pos + 1]
            pos += 2
            path = aliases.get(new, new)
            aliases[old] = path
        else:
            path = aliases.get(path, path)
        commits[-1]["files"].append((path, added, deleted))
    return commits


def is_excluded(path, patterns):
    return any(fnmatch.fnmatch(path, pattern) or (pattern.endswith("/") and path.startswith(pattern))
               for pattern in patterns)


def read_history(repo, since, exclude):
    fmt = "--format=%x1e%H%x1f%s"
    if subprocess.run(["git", "-C", repo, "rev-parse", "--verify", "--quiet", "HEAD"],
                      capture_output=True, check=False).returncode != 0:
        return []
    out = git(repo, "log", "-z", "--numstat", "-M", "--no-merges", f"--since={since}", fmt)
    commits = parse_log(out.decode("utf-8", errors="replace"))
    if not exclude:
        return commits
    kept = []
    for commit in commits:
        files = [entry for entry in commit["files"] if not is_excluded(entry[0], exclude)]
        if files or not commit["files"]:
            kept.append({**commit, "files": files})
    return kept


def tracked_files(repo):
    out = git(repo, "ls-files", "-z").decode("utf-8", errors="replace")
    return {name for name in out.split("\0") if name}


def measure_file(path):
    try:
        with open(path, "rb") as handle:
            data = handle.read()
        if b"\0" in data:
            return None
        text = data.decode("utf-8")
    except (OSError, UnicodeDecodeError):
        return None
    loc = 0
    width = 0
    for line in text.splitlines():
        if not line.strip():
            continue
        loc += 1
        indent = line[: len(line) - len(line.lstrip(" \t"))]
        width += indent.count(" ") + indent.count("\t") * 4
    return loc, width // 4


def collect_hotspots(repo, commits, tracked):
    stats = defaultdict(lambda: {"commits": 0, "added": 0, "deleted": 0})
    for commit in commits:
        for path, added, deleted in commit["files"]:
            if path not in tracked or added == "-":
                continue
            entry = stats[path]
            entry["commits"] += 1
            entry["added"] += int(added)
            entry["deleted"] += int(deleted)
    rows = []
    for path, entry in stats.items():
        measured = measure_file(os.path.join(repo, path))
        if measured is None:
            continue
        loc, complexity = measured
        rows.append({"file": path, **entry, "loc": loc, "complexity": complexity,
                     "score": entry["commits"] * complexity})
    rows.sort(key=lambda row: (-row["score"], -row["commits"], row["file"]))
    return rows


def collect_coupling(commits, known_files, max_files, min_shared):
    shared = Counter()
    commit_counts = Counter()
    bulk = 0
    for commit in commits:
        names = sorted({path for path, added, _d in commit["files"]
                        if path in known_files and added != "-"})
        if len(commit["files"]) > max_files:
            bulk += 1
            continue
        commit_counts.update(names)
        shared.update(itertools.combinations(names, 2))
    rows = []
    for (first, second), count in shared.items():
        if count < min_shared:
            continue
        mean = (commit_counts[first] + commit_counts[second]) / 2
        rows.append({"file_a": first, "file_b": second, "shared": count,
                     "degree": round(count / mean * 100, 1)})
    rows.sort(key=lambda row: (-row["shared"], -row["degree"], row["file_a"], row["file_b"]))
    return rows, bulk


def run_hotspots(args):
    commits = read_history(args.repo, args.since, args.exclude)
    hotspots = collect_hotspots(args.repo, commits, tracked_files(args.repo))
    known_files = {row["file"] for row in hotspots}
    coupling, bulk = collect_coupling(commits, known_files, args.max_files, args.min_shared)
    return {"command": "hotspots", "since": args.since, "exclude": args.exclude,
            "commits": len(commits), "bulk_skipped": bulk, "hotspots": hotspots[: args.top],
            "coupling": coupling[: args.top]}


def top_level_dir(path):
    return path.split("/", 1)[0] if "/" in path else "."


def run_pain(args):
    commits = read_history(args.repo, args.since, args.exclude)
    pain_commits = []
    files = defaultdict(lambda: {"fixes": 0, "reverts": 0, "shas": []})
    dirs = defaultdict(lambda: {"fixes": 0, "reverts": 0})
    totals = {"fixes": 0, "reverts": 0}
    for commit in commits:
        if not PAIN_WORDS.search(commit["subject"]):
            continue
        is_revert = bool(REVERT_WORDS.search(commit["subject"]))
        kind = "reverts" if is_revert else "fixes"
        totals[kind] += 1
        paths = {path for path, _a, _d in commit["files"]}
        pain_commits.append({"sha": commit["sha"][:7], "kind": "revert" if is_revert else "fix",
                             "subject": commit["subject"], "files": len(paths)})
        for path in paths:
            files[path][kind] += 1
            if len(files[path]["shas"]) < 3:
                files[path]["shas"].append(commit["sha"][:7])
        for directory in {top_level_dir(path) for path in paths}:
            dirs[directory][kind] += 1
    file_rows = [{"file": path, **entry} for path, entry in files.items()]
    file_rows.sort(key=lambda r: (-(r["fixes"] + r["reverts"]), -r["reverts"], r["file"]))
    dir_rows = [{"dir": name, **entry} for name, entry in dirs.items()]
    dir_rows.sort(key=lambda r: (-(r["fixes"] + r["reverts"]), r["dir"]))
    return {"command": "pain", "since": args.since, "exclude": args.exclude,
            "commits": len(commits), "totals": totals, "pain_commits": pain_commits[: args.top],
            "files": file_rows[: args.top],
            "directories": dir_rows[: args.top]}


def cell(value):
    return str(value).replace("\\", "\\\\").replace("|", "\\|").replace("\r", " ").replace("\n", " ")


def table(headers, rows):
    lines = ["| " + " | ".join(headers) + " |", "|" + "---|" * len(headers)]
    lines += ["| " + " | ".join(cell(value) for value in row) + " |" for row in rows]
    return "\n".join(lines)


def exclude_note(data):
    return f", excluding {', '.join(data['exclude'])}" if data["exclude"] else ""


def render_hotspots(data):
    header = (f"Hotspots since {data['since']}: {data['commits']} commits analyzed, "
              f"{data['bulk_skipped']} bulk commits skipped{exclude_note(data)}")
    spots = table(
        ["rank", "file", "commits", "churn (+a/-d)", "LOC", "complexity", "score"],
        [(i, r["file"], r["commits"], f"+{r['added']}/-{r['deleted']}", r["loc"],
          r["complexity"], r["score"]) for i, r in enumerate(data["hotspots"], 1)])
    coupling = table(
        ["file A", "file B", "shared", "degree %"],
        [(r["file_a"], r["file_b"], r["shared"], r["degree"]) for r in data["coupling"]])
    return f"{header}\n\n{spots}\n\n{coupling}"


def render_pain(data):
    totals = data["totals"]
    header = (f"Pain since {data['since']}: {data['commits']} commits analyzed, "
              f"{totals['fixes']} fixes, {totals['reverts']} reverts{exclude_note(data)}")
    commits = table(["sha", "kind", "subject", "files"],
                    [(r["sha"], r["kind"], r["subject"], r["files"]) for r in data["pain_commits"]])
    files = table(["file", "fixes", "reverts", "sample shas"],
                  [(r["file"], r["fixes"], r["reverts"], ", ".join(r["shas"]))
                   for r in data["files"]])
    dirs = table(["dir", "fixes", "reverts"],
                 [(r["dir"], r["fixes"], r["reverts"]) for r in data["directories"]])
    return f"{header}\n\n{commits}\n\n{files}\n\n{dirs}"


def build_parser():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("hotspots", "pain"):
        cmd = sub.add_parser(name)
        cmd.add_argument("--repo", default=os.environ.get("GIT_SIGNALS_REPO") or os.getcwd())
        cmd.add_argument("--since", default="12 months ago")
        cmd.add_argument("--top", type=int, default=15)
        cmd.add_argument("--exclude", action="append", default=[], metavar="GLOB")
        cmd.add_argument("--format", choices=("md", "json"), default="md")
        if name == "hotspots":
            cmd.add_argument("--max-files", type=int, default=30)
            cmd.add_argument("--min-shared", type=int, default=3)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    args.repo = resolve_repo(args.repo)
    data = run_hotspots(args) if args.command == "hotspots" else run_pain(args)
    if args.format == "json":
        print(json.dumps(data, indent=2))
    else:
        render = render_hotspots if args.command == "hotspots" else render_pain
        print(render(data))
    return 0


if __name__ == "__main__":
    sys.exit(main())
