"""Validation of a run folder for slop_audit.py. Stdlib only."""
import glob
import hashlib
import json
import os
import re

from slop_inventory import INVENTORY_FILE, InputError, is_inside, is_link

TYPE_KEY = re.compile(r"[a-z]+(-[a-z]+)*")
RISKS = ("high", "medium", "low")
VERDICTS = {"slop": ("removable", "needed", "uncertain"),
            "bug": ("confirmed", "rejected", "uncertain", "test-gap")}
RANGE_FIELDS = ("path", "start", "end")
REQUIRED = {"read": ("batch", "path"),
            "slop": ("id", "type", "replacement_lines", "claim") + RANGE_FIELDS,
            "bug": ("id", "claim") + RANGE_FIELDS,
            "helper": ("name", "does") + RANGE_FIELDS}
VERDICT_REQUIRED = ("id", "verdict", "risk", "evidence")
INT_FIELDS = ("start", "end", "lines", "replacement_lines")


def is_type_key(value):
    return isinstance(value, str) and TYPE_KEY.fullmatch(value) is not None


def load_json(path):
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError) as error:
        raise InputError(f"cannot use {path}: {error}") from error


def load_run(out):
    inventory = load_json(os.path.join(out, INVENTORY_FILE))
    try:
        root = inventory["root"]
        files = {record["path"]: record for record in inventory["files"]}
        skipped = inventory["skipped"]
    except (KeyError, TypeError) as error:
        raise InputError(f"inventory is missing {error}") from error
    if not os.path.isdir(root):
        raise InputError(f"audited root is gone: {root}")
    if is_inside(out, root):
        raise InputError("the run folder must be outside the audited root")
    batches = [load_json(p) for p in sorted(glob.glob(os.path.join(glob.escape(out), "batches", "*.json")))]
    missing = {name for record in files.values() for name in record["batches"]} - {b["id"] for b in batches}
    if missing:
        raise InputError(f"batch files are missing: {', '.join(sorted(missing))}")
    return {"out": out, "root": root, "files": files, "skipped": skipped, "batches": batches}


def normalize_path(path, root):
    if os.path.isabs(path):
        path = os.path.relpath(os.path.realpath(path), root)
    return os.path.normpath(path)


def read_jsonl(out, folder, problems):
    for path in sorted(glob.glob(os.path.join(glob.escape(out), folder, "*.jsonl"))):
        name = f"{folder}/{os.path.basename(path)}"
        with open(path, "rb") as handle:
            for number, raw in enumerate(handle, 1):
                if not raw.strip():
                    continue
                where = f"{name}:{number}"
                try:
                    value = json.loads(raw.decode("utf-8"))
                except (ValueError, RecursionError):
                    value = None
                if isinstance(value, dict):
                    yield where, value
                else:
                    problems.append(f"{where}: malformed JSON line")


def field_problems(where, item, required):
    out = [f"{where}: missing required field {key}" for key in required
           if item.get(key) in (None, "")]
    for key, value in item.items():
        if key in INT_FIELDS:
            valid = type(value) is int and value >= 0
        elif key == "with":
            valid = isinstance(value, list) and all(isinstance(v, str) for v in value)
        else:
            valid = isinstance(value, str) or key not in required
        if not valid:
            out.append(f"{where}: bad value for {key}")
    return out


def range_problems(label, item, lines):
    if 1 <= item["start"] <= item["end"] <= lines:
        return []
    return [f"{label}: range {item['start']}-{item['end']} is outside 1-{lines} or reversed"]


def load_findings(run, problems):
    findings, receipts = {}, []
    for where, item in read_jsonl(run["out"], "findings", problems):
        kind = item.get("kind")
        if not isinstance(kind, str) or kind not in REQUIRED:
            problems.append(f"{where}: unknown kind {kind!r}")
            continue
        required = REQUIRED[kind]
        if kind == "read":
            required += ("start", "end") if "start" in item or "end" in item else ("lines",)
        bad = field_problems(where, item, required)
        if bad:
            problems.extend(bad)
            continue
        item["path"] = normalize_path(item["path"], run["root"])
        record = run["files"].get(item["path"])
        if record is None:
            problems.append(f"{where}: path not in inventory: {item['path']}")
            continue
        if kind == "read":
            receipts.append(item)
        else:
            problems.extend(range_problems(where, item, record["lines"]))
        if kind == "slop" and not is_type_key(item["type"]):
            problems.append(f"{where}: type is not a kebab-case key {item['type']!r}")
        if kind in VERDICTS:
            if item["id"] in findings:
                problems.append(f"{where}: duplicate finding id {item['id']}")
            else:
                findings[item["id"]] = item
    return findings, receipts


def source_problems(run):
    out = []
    for path, record in run["files"].items():
        full = os.path.join(run["root"], path)
        if not os.path.isfile(full) or is_link(run["root"], path):
            out.append(f"source file disappeared since plan: {path}")
            continue
        with open(full, "rb") as handle:
            if hashlib.sha256(handle.read()).hexdigest() != record["sha256"]:
                out.append(f"source file changed since plan: {path}")
    return out


def receipt_problems(run, receipts):
    listed = {(batch["id"], entry["path"]) for batch in run["batches"] for entry in batch["entries"]}
    out = [f"{batch_id} {path}: missing from the batch file"
           for path, record in run["files"].items() for batch_id in record["batches"]
           if (batch_id, path) not in listed]
    for batch in run["batches"]:
        for entry in batch["entries"]:
            if "start" in entry:
                want = {"start": entry["start"], "end": entry["end"]}
            else:
                want = {"lines": run["files"][entry["path"]]["lines"]}
            whole = {"start": 1, "end": want.get("lines")}
            mine = [r for r in receipts
                    if r["batch"] == batch["id"] and r["path"] == entry["path"]]
            if any(all(r.get(k) == v for k, v in want.items()) and
                   ("start" in entry or all(r.get(k, v) == v for k, v in whole.items()))
                   for r in mine):
                continue
            expected = " ".join(f"{k}={v}" for k, v in want.items() if k != "lines")
            problem = "receipt does not match" if mine else "no read receipt"
            out.append(f"{batch['id']} {entry['path']}: {problem} {expected}".rstrip())
    return out


def load_verdicts(run, findings, problems):
    verdicts, seen = {}, set()
    for where, item in read_jsonl(run["out"], "verdicts", problems):
        bad = field_problems(where, item, VERDICT_REQUIRED)
        if bad:
            problems.extend(bad)
            if isinstance(item.get("id"), str):
                seen.add(item["id"])
            continue
        uid = item["id"]
        finding = findings.get(uid)
        if finding is None:
            problems.append(f"{where}: verdict for unknown id {uid}")
            continue
        if uid in seen:
            problems.append(f"{where}: second verdict for {uid}")
            continue
        seen.add(uid)
        if item["verdict"] not in VERDICTS[finding["kind"]]:
            problems.append(f"{where}: verdict {item['verdict']!r} not allowed for a {finding['kind']}")
        if "type" in item and not is_type_key(item["type"]):
            problems.append(f"{where}: type is not a kebab-case key {item['type']!r}")
        if item["risk"] not in RISKS:
            problems.append(f"{where}: unknown risk {item['risk']!r}")
        corrected = {**finding, **{k: item[k] for k in ("start", "end") if k in item}}
        if corrected != finding:
            problems.extend(range_problems(where, corrected, run["files"][finding["path"]]["lines"]))
        verdicts[uid] = item
    for uid, finding in findings.items():
        if uid not in seen:
            problems.append(f"no verdict for {uid}")
        for partner in finding.get("with", []) if finding["kind"] == "slop" else []:
            if findings.get(partner, {}).get("kind") != "slop":
                problems.append(f"{uid}: unknown id in with: {partner}")
    return verdicts


def check(run, stages):
    problems = []
    findings, receipts = load_findings(run, problems)
    problems += source_problems(run)
    if "read" in stages:
        problems += receipt_problems(run, receipts)
    verdicts = load_verdicts(run, findings, problems) if "verdict" in stages else {}
    return problems, findings, verdicts
