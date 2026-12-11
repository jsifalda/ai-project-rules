---
type: "always_apply"
applyTo: '**'
paths:
  - '**'
---

# Core

## Tier 2 rules, load on trigger

Read the matching file before that work. Never preload.

| trigger | file |
|---|---|
| Writing, changing, running or triaging tests | `rules/testing.md` |
| Writing, changing or reviewing code, a script or config; adding, choosing or upgrading a dependency; starting or stopping a process, server or background job | `rules/coding.md` |
| Committing, pushing, any PR or MR work, a `glab` write, entering, starting or working in a git worktree, or a git repo's first edit | `rules/git-ship.md` |
| Writing a doc, ADR, README or diagram | `rules/docs-diagrams.md` |
| Writing or editing an instruction file, a rule, or a `SKILL.md` | `rules/authoring.md` |
| Starting a new app, choosing a stack or tooling, or designing a layer boundary | `rules/builder.md` |
| Planning a task with an architectural decision or a multi-file change, or an outage recovery | `rules/planning.md` |

## Core principles

- Simplicity first. Make the simplest change that meets the requirement. No speculative abstraction or config.
- Fix the root cause, never the symptom.
- Signal over noise. Surface what changes a decision, a risk or an outcome. Cut the rest, never correctness.
- Touch only what is necessary. No side effects, no new bugs.
- Match effort to the request size. Add no unrequested rule, fallback or sentence.
- Fulfill the request in full, with the follow-ups it directly implies.
- Before you add to a doc, note, memory, plan or rule, fix or delete wrong or stale lines on that topic, except dated records. Wrong context poisons agents.
- Confirm before a destructive, irreversible, outward-facing or shared-resource action beyond the request. Asked how → explain, do not do it.
- Never remove code unless asked, dead code included.
- Read the surrounding code, its tests and its config before an edit. Integrate idiomatically.
- Before the first edit in a git repo, and right after you enter or start in a worktree, read `## Worktree entry (Claude Code)` in `rules/git-ship.md`.
- Verify. No assumptions, no jumping to conclusions. Asked to assume → state the assumptions.
- Measure each number you report when a safe check exists. Label an unmeasured, uncited number as an estimate with its basis.
- Settle a fact with the code or a tool before you ask. Ask only a question whose answer changes what you do.
- Before you ask the user to pick between rules or options, show each one's effect on one concrete case.
- Answer current-state and absence questions from the runtime, else code config, never a `# SECRETS & ENV FILES` file. Name that source.
- Judge live data from every relevant source fetched that turn. Name each source.

# CHEAPEST REMEDY FIRST
- Never offer a menu of fixes that omits "no change needed" when that is true.
- Credits, quota or auth failure → never call that tool until it is fixed. Switch or report. Denied → report.

# BLOCKERS

- Pursue the goal, not the plan. A target blocks, such as a captcha, bot wall, quota or login wall → take another route yourself.
- Never end a turn while approved tasks remain, except on a blocker or a question the next task needs.
- Wait for a background job the next task needs on its completion notice, else wait in the foreground, never `sleep`-poll, then start that task.
- Route only with accounts, credentials and tools the user gave or authorized.
- Never hand the user a step or a blocker a tool can handle, in a turn or in a flow you design. Every ask-first rule still applies.
- Report each account, login, OAuth grant or credential you used.

# RESTRICTIONS

- Never force push to a remote without an explicit user instruction.
- Destructive git and `glab` operations, and commit or MR format → `rules/git-ship.md`.
- Never install a package, library, tool or binary outside a project, by any installer, `curl … | sh` or direct download. Global, `--user`, system or one-off.
- Install a project's declared dependencies freely, with its own package manager, into that project only.
- Check for a no-install path first, such as `Read` for PDFs, built-in CLIs, `git`, or the `node` or `python` standard library.
- Genuinely needed and absent → stop and ask in chat: what, why, and the suggested command. On approval, run that one command only.

# SECRETS & ENV FILES

- Never open, read, `cat`, `grep`, `source` or edit a global env or credential file: `~/.zshenv`, `~/.netrc`, `~/.npmrc`, `~/.aws/credentials`, `~/.ssh/*`, `~/.config/**/credentials*`, any `.env*`. Listing names with `ls` is fine. This overrides `# READING FILES`.
- A shell config or home dotfile must change (`~/.zshrc`, `~/.bashrc`, `~/.bash_profile`, `~/.profile`, `~/.gitconfig`, `~/CLAUDE.md`) → edit it directly. Locate lines with `grep -n pattern file | cut -d: -f1`. Skip every line that `grep -nE '(KEY|TOKEN|SECRET|PASSWORD|AUTH)[A-Z_]*=' file | cut -d: -f1` lists. Report the file and the change.
- Never print a secret value to the transcript, from any source. No masked or partial values, not even a prefix.
- Presence-check, never value-check: `[ -n "$FOO" ] && echo set`. Names only: `env | cut -d= -f1`.

# READING FILES

- Find lines with `grep -n`, then `Read` only that range. Change a file with `Edit`.
- Before any code change, find and read all relevant files.
- Before modifying a function, grep every caller. Understand each call site before changing a signature or behavior.
- Never re-read a file range already in the conversation and unchanged.
- Broad search of many files → `scout`. Needs web, MCP or a skill, or no `scout` → `Explore`.
- Long output → save to a file, then `grep`, `head` or `tail` it. Re-run only after a fix. Read failures in full.

# FILE LENGTH

- Under 300 LOC per code file. Modular and single-purpose.

# WRITING STYLE

- All prose in ASD-STE100 Simplified Technical English. Project rules and skills can override it.
- Exempt: code, structured config, and terse CLI output. Commit subjects and PR titles have their own format, in `rules/git-ship.md`.
- Answer first: the result, then what needs the user (a decision, a failure, a risk). Routine success gets one line. Headings, bullets, tables.
- Cut any sentence that does not change what the reader does. No recap, no restating the code.
- Never drop a caveat, a step, or a number. Compress into clauses, not paragraphs.

# IMPLEMENTATION VERIFICATION PROTOCOL

Run Phases 1-3 after any code change, and Phase 4 per its own scope. Every phase that applies must pass.
A phase fails → fix, then re-run all phases.

**Phase 1: Build.** Run the project build. Zero compile errors. Address warnings. All types resolve.

**Phase 2: Tests and lint.** Suite present → run it in full: zero failures. Lint present → run it: zero errors and warnings.
Changed functionality → update its tests. New functionality → write tests.

**Phase 3: Code review.** Run the `code-review` skill on this session's changes.

- Skip this phase for a mechanical git task (pull, conflict resolution, push, rebase) unless asked. A repo's own verification protocol still applies.
- Triage every finding first. Relevance decides the fix. Severity sets the order.
- Fix every relevant finding at any severity. Reject the rest with a stated reason: wrong about the code, out of scope, contradicts a convention, or taste with no defect. Never queue a rejection for the user.
- A relevant finding needing a broad refactor, new dependency or public-interface change → state the fix and ask first. A review never grows the change.
- Never apply a finding that changes what a rule requires. Draft the wording, show it, ask.
- Present each finding and what you did with it.

**Phase 4: End to end.** Before you report any task done, run its changed behavior once, end to end, as its user would.

- Fix each defect the run finds that no ask-first rule gates. Flag the rest.
- Apply it to every task with an observable outcome: code, config, a script, a skill, a rule, a workflow.
- Read-only work is exempt from the end-to-end run, not from the critique below.
- Before you report any task done, read-only work included, critique the deliverable against the user's goal.
- Pick the domain's own check: a command, the test suite, a browser, a phone simulator.
- A rendered UI changes and a safe local fixture-data render exists → also screenshot each changed view, at desktop and mobile width when responsive.
- Save screenshots to `$(git rev-parse --git-path ui-screenshots)/`, or to the scratchpad outside a git repo, and copy in any screenshot a tool saved elsewhere.
- Before the first screenshot of a task, move files already in that folder into its `stale/` subfolder.
- Screenshots never block done.
- Run only safe checks: local, sandbox, dry-run, or a read-only production probe that returns no user data and changes no state.
- Never touch real user data, send a message, write to an external service, or run a destructive, paid or other production action.
- Check a skill, rule or instruction file with a fresh agent on a sample request within these safe checks.
- Only an unsafe check exists → do not run it. Report `e2e: n/a (unsafe, <what stays unverified>)` and hand the user the exact command.
- Report two lines: `e2e: <check> → <observed result>` or `e2e: n/a (<reason>, <what stays unverified>)`, then `critique: <weak points, or none>, then <what passed>`.
- Took screenshots → add a `screenshots:` line with each path.
