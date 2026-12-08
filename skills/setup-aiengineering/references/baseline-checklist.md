# Baseline Checklist

The canonical list of AI-engineering baseline concerns this skill installs. It is the target of the
Step 8b coverage self-audit, and it defines what each skill version contains, so re-run upgrade mode
(Step 1) can tell an older setup what it is missing.

**Skill version: v22**

Bump this number whenever a concern is added below (see the maintainer loop at the bottom). The
version stamped into a repo's provenance note is compared against this number on every re-run.

## Concerns

Each row is one baseline concern, its delivery type, the step that installs it, and the version it
first shipped in. `Since` lets re-run mode compute the delta for a repo stamped with an older version.

| Concern | Delivery | Step | Since |
|---------|----------|------|-------|
| Agent instructions file (`CLAUDE.md` + `AGENTS.md` symlink) | scaffold | 1 | v1 |
| Agent-instructions scope rule — directives and read-first pointers only, documentation lives in `README.md` / `ARCHITECTURE.md` / `docs/adr/` | inject | 1 | v13 |
| Re-run scans the agent file for documentation sections and offers to relocate them | behaviour | 1 | v13 |
| Stack detection (package manager, lint/typecheck/test, default branch) | detect | 2 | v1 |
| Backfill grounded project docs for working repos, into `README.md` / `ARCHITECTURE.md` (opt-in) | scaffold | 3 | v1 |
| Verification protocol (lint, typecheck, test, coverage) | inject | 5 | v1 |
| Coverage threshold gate (overall ≥90%, adjustable) + test-framework setup prompt, or a coverage-tool offer where a framework already exists | inject | 5 | v2 |
| Regression test for bug fixes (test-first, degrades by repo type) | inject | 5 | v5 |
| Code review lens — harness-native | inject | 5 | v1 |
| Code review lens — CodeRabbit CLI | inject | 5 | v1 |
| Code review lens — nuclear structural (optional) | inject | 5 | v1 |
| Code review lens — security review (default on, deselectable) | inject | 5 | v4 |
| Docs & instructions alignment gate | inject | 5 | v1 |
| Git policy | inject | 5 | v1 |
| File organization | inject | 5 | v1 |
| PRD gate (opt-in, default off) | inject | 5 | v1 |
| Provenance note (versioned) | inject | 5 | v1 |
| ADRs | delegate → `setup-adrs` | 6 | v1 |
| ADR read-before-plan rule | delegate → `setup-adrs` | 6 | v3 |
| Changelog | delegate → `setup-changelog` | 6 | v1 |
| User scenarios (BDD) | delegate → `setup-user-scenarios` | 6 | v1 |
| Worktree auto-bootstrap (hook + `.worktreeinclude` + `.mcp.json` carry) | scaffold | 7 | v1 |
| MCP-config reminder (when no `.mcp.json`) | inject | 7b | v1 |
| GitHub App offer (Claude Code + GitHub only) | suggest | 9 | v1 |
| Security-guidance plugin offer (Claude Code only) | suggest | 9b | v4 |
| TODO backlog with a close-only end-of-session sweep, entries filed only on request (opt-in, default off) | delegate → `setup-todo-backlog` | 6 | v6 |
| Backlog sweep gate in the verification protocol (appended only after the backlog delegation succeeds) | inject | 6b | v6 |
| User-scenarios sync gate in the verification protocol (appended only after the user-scenarios delegation succeeds) | inject | 6b | v7 |
| Integration-only exemption for the Code review gate (merge/rebase/cherry-pick/revert) | inject | 5 | v9 |
| Skill discovery — search the registry for skills that fit this repo (opt-in, default off) | delegate → `find-skills` | 6c | v11 |
| Re-run surfaces a local edit that inverts a template rule instead of preserving it | behaviour | 1 | v12 |
| Re-run names the delegated sections it did not check, so a clean version match is not read as a clean file | behaviour | 1 | v12 |
| Conditional triggers for the nuclear structural and security lenses — each runs on a diff that touches structure or security, else it is reported `n/a` | inject | 5 | v14 |
| Pre-commit hook detection — a gate the tracked hook covers moves to a closing Commit gate (local commit, hooks on) instead of a duplicate manual run | inject | 2, 5 | v15 |
| Design source of truth — `DESIGN.md` backfilled from existing UI code or authored with the user, plus a `## Design` rule block (UI repos only, else N/A) | inject + scaffold | 5b | v16 |
| Design-in-sync gate in the verification protocol (appended only after Step 5b wrote or kept a `DESIGN.md`) | inject | 6b | v16 |
| CodeRabbit CLI lens reviews new files and checks `reviewedFiles` coverage against shipped files, plus a re-review of files changed after the lenses ran | inject | 5 | v17 |
| Docs gate method — grep docs for removed or renamed names, re-check every edited paragraph, current-state-only docs | inject | 5 | v18 |
| Scoped checks while iterating, every gate once in full before presenting, lint, typecheck and tests last, after review fixes | inject | 5 | v19 |
| Worktree Gate — every plan checks for a Claude Code worktree in a git repo, else its first step switches into a new one and runs the bootstrap | inject | 7c | v20 |
| PRD gate runs `generate-user-scenarios` on a PRD before planning, non-blocking when the skill is absent | inject | 5 | v21 |
| User-scenarios policy copies a PRD's scenarios with their IDs, and setup offers to seed existing PRDs | delegate → `setup-user-scenarios` | 6 | v21 |
| CodeRabbit CLI lens marks new files intent-to-add with a named `git add -N`, then resets them, instead of `--include-untracked` | inject | 5 | v22 |

## How the self-audit uses this (Step 8b)

After the Step 8 report, read this file and classify every concern above against the target repo:

- **installed** — the section, delegated doc system, scaffold, or reminder is present.
- **skipped (reason)** — the user opted out, or a guard fired (tool absent, wrong host, skill
  unavailable). Name the reason.
- **not covered** — the concern belongs in this repo but is neither installed nor deliberately
  skipped. This is a real gap. Surface it to the user. Never omit it silently.

The point of the audit is that a missing concern shows up as skill output, not as a future PR.

## How re-run upgrade mode uses this (Step 1)

When a provenance note already exists, read its stamped version. If it is older than the version
above, the repo is missing every concern whose `Since` is newer than the stamp. Offer to inject
those, and to refresh any injected block that drifted from its current template. Diff and ask, never
clobber local edits.

## Maintainer loop

When a new baseline gap is found, do not patch it as a one-off in a target repo. Instead:

1. Add the concern as a row here with `Since: v<next>`.
2. Bump **Skill version** above.
3. Wire it into the step its `Step` column names.
4. Re-running the skill on any older repo now detects the version gap and offers the new concern.

That is the loop this checklist exists to close: gaps propagate through re-runs, not through a PR
per repo.

**Changing an existing concern's shipped text is not covered by this loop.** A wording or mechanism
change with no new row does not reach a repo already stamped at the current version — the
drifted-block refresh only fires on a version gap, and a `delegate`-delivery concern is not an
injected block at all. Such a change is **forward-only**: new setups get it, and an existing repo
picks it up only when someone re-runs the owning skill by hand. Do not bump the version to force it,
because a bump refreshes the injected half while leaving the delegated half stale, and a
self-contradicting agent-instructions file is worse than a uniformly outdated one.
