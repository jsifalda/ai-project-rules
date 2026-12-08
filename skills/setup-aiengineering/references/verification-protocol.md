# Verification Protocol Template

Inject the `## Mandatory Verification After Code Changes` section below into the project's agent
instructions file. **Substitute the `{{...}}` placeholders** with commands detected from the repo
(see the detection table). **Omit any gate whose tool was not detected** — never inject an empty or
guessed command.

## Stack detection

Detect each gate independently from the repo. A gate with no tool is dropped from the injected
block. The **Code review** and **Docs & instructions alignment** gates are tool-agnostic and always
kept.

The **regression test for bug fixes** gate has no command of its own. Unlike a gate that is only
kept or dropped, it also has a dormant state:

- **Source repo with a test framework** → gate is **enforced** as written.
- **Source repo without a test framework** → gate is **kept as prose, dormant and unenforced**. It
  sets the intent for when tests land, and pairs with the `references/test-setup.md` offer. It has no
  command to substitute, so nothing here is empty or guessed — same class as the tool-agnostic code
  review and docs gates, which are always kept.
- **Config / no-source repo** (nothing to fix a bug in) → gate is **dropped**, exactly alongside the
  test and coverage gates it already drops.

| Gate | JS/TS | Python | Go | Rust | Config / IaC |
|------|-------|--------|----|------|--------------|
| Lint `{{LINT_CMD}}` | `<pm> run lint` (lint script) or `<pm> exec eslint .` | `ruff check .` / `flake8` | `go vet ./...` / `golangci-lint run` | `cargo clippy` | `hadolint <Dockerfile>`, `yamllint .`, `shellcheck <scripts>`, `terraform fmt -check` / `tflint` — only if the tool is on PATH |
| Typecheck `{{TYPECHECK_CMD}}` | `<pm> exec tsc --noEmit` (needs `tsconfig.json`) | `mypy .` (if configured) | — | — | — |
| Test `{{TEST_CMD}}` (subsumed by Coverage below — run Coverage once for both) | `<pm> test` / `<pm> exec vitest run` | `pytest` | `go test ./...` | `cargo test` | — |
| Coverage `{{COVERAGE_CMD}}` (subsumes Test — run once, read both assertions from it) | `<pm> exec vitest run --coverage` (or `<pm> exec jest --coverage`) with the threshold set in config (`coverage.thresholds` / `coverageThreshold`) — the runner enforces `{{COVERAGE_THRESHOLD}}` | `pytest --cov --cov-fail-under={{COVERAGE_THRESHOLD}}` | `go test -coverprofile=coverage.out ./...` then a threshold check on the total (e.g. `go tool cover -func=coverage.out`, fail if total < `{{COVERAGE_THRESHOLD}}`) | `cargo llvm-cov --fail-under-lines {{COVERAGE_THRESHOLD}}` (or `cargo tarpaulin --fail-under {{COVERAGE_THRESHOLD}}`) | — |

- `<pm>` = detected package manager: `pnpm` (`pnpm-lock.yaml`), `yarn` (`yarn.lock`), `npm`
  (`package-lock.json`). Default `npm` if a `package.json` exists with no lockfile.
- `{{DEFAULT_BRANCH}}` = the repo's default branch (`git symbolic-ref --short refs/remotes/origin/HEAD`
  stripped of `origin/`, or `git branch --show-current`; fall back to `main`).
- `{{COVERAGE_THRESHOLD}}` defaults to `90` and is user-adjustable at setup time. A repo's current
  real coverage may sit below it — the gate is aspirational for future changes, so the user may pick
  a lower starting number and raise it later.
- **`{{COVERAGE_CMD}}` subsumes `{{TEST_CMD}}` on every stack in this table.** The coverage command
  runs the same tests as the bare test command and adds the threshold check on top. Run
  `{{COVERAGE_CMD}}` once per change. Read both assertions from that one run — zero test failures,
  and the coverage threshold. Do not also run `{{TEST_CMD}}` on its own.
  A coverage run costs a fraction more than a bare test run, not double. A second bare run after it
  costs time and checks nothing new.
- **Derive `{{COVERAGE_CMD}}` from the test script, do not write a parallel command.** The
  subsumption holds only when both commands run the same tests. A `<pm> test` script can carry
  config, projects, environments, or filters that a hand-built `<pm> exec … --coverage` bypasses.
  Add the coverage flag to the configured test command. When you cannot, wire both commands and
  record why in the project's own agent instructions.
- **Exception** — the subsumption above holds only when the coverage tool does not change the
  tests' own behavior. A provider that rewrites the code under test, such as Istanbul-style
  instrumentation, still runs the same tests, so it stays safe to merge. A project with real
  evidence that instrumentation changes test behavior runs both commands. That project records why
  in its own agent instructions.
- **Degraded form of the Tests and coverage gate — test framework on disk, no coverage tool
  wired.** Inject the bullet below in place of the full **Tests and coverage** bullet, and
  substitute neither coverage placeholder. Restore the full bullet once a coverage tool lands.

  > - **Tests** — run `{{TEST_CMD}}` once. It must report zero test failures. Read the printed test
  >   counts. Do not read the absence of the word "failed" as a pass — a run that executes nothing
  >   also shows no failures. Read the command's own exit status, not a pipe's. A downstream `grep`
  >   or filter can report success for a run that failed.
  >
  >   Every new production module or feature gets a co-located test file. A feature added inside an
  >   existing module counts: new behavior needs new tests, wherever it lands. Tests must cover (1)
  >   the main business goal, (2) the main user flow, and (3) error/edge cases (failure paths,
  >   empty/invalid inputs). Updating existing mocks is necessary but **not** sufficient — new logic
  >   needs dedicated tests. Exempt: pure type-only files, generated code, trivial re-exports,
  >   config.
  >
  >   This repo has no coverage tool wired, so this gate carries no coverage threshold. Adopt one to
  >   restore that half.

  The **Regression test for bug fixes** gate is unchanged in this state — it stays enforced, and its
  sentence about the coverage-threshold assertion is dropped along with the threshold.
- **No lint/typecheck/test tool at all** → inject the **Code review** and **Docs & instructions
  alignment** gates plus the "no automated gates found" note at the bottom, and tell the user. Note
  the split: whether the **regression gate** also survives here turns on *source code*, not *tooling*.
  A source repo with no tooling still keeps it as dormant prose; only a config / no-source repo drops
  it.
- **The tail gates (User scenarios in sync, Design in sync, Backlog sweep) have no stack signal
  at all** — nothing here detects them from lint, typecheck, or test tooling. Each one is
  stack-independent, and selection alone earns none of them: each points at a doc or policy
  section installed by something else in this skill — the user-scenarios gate at the BDD scenario
  doc (`setup-user-scenarios`), the design gate at the `DESIGN.md` that SKILL.md Step 5b writes or
  keeps, the backlog sweep at the `## TODO / Known issues` policy (`setup-todo-backlog`). Each
  ships **only after its own source actually lands** (SKILL.md Step 6b), which is why they are
  appended there rather than injected here with the other gates. Append them last among the gates,
  in the order written below — user-scenarios sync, then design sync, then backlog sweep — but
  above the **Commit** gate when it ships. A repo appends only the tail gates that
  qualify. A repo that appends none, with no **Commit** gate either, ends at the docs & instructions
  alignment gate.
  **No tail gate body below carries meta-guidance** — every condition governing whether they ship
  lives here and in the note at the bottom, so Step 6b can copy each gate verbatim into a repo
  without leaking skill-authoring instructions into that repo's agent instructions.
- **Pre-commit hook coverage** — check whether a tracked pre-commit hook already runs a gate above,
  so the agent does not run it twice:
  - Count only a hook config tracked in the repo — `.husky/pre-commit`, `lefthook.yml` /
    `.lefthook.yml`, `.pre-commit-config.yaml`, `simple-git-hooks` in `package.json`, or a tracked
    directory named by `git config core.hooksPath`. An untracked `.git/hooks/pre-commit` alone does
    not count — other clones do not have it.
  - Resolve what the hook runs, following delegation (e.g. `lint-staged` → its config in
    `package.json` or `.lintstagedrc*`).
  - A hook covers a gate only when it runs the same tool with the same pass condition over at least
    the changed files. `lint-staged` on staged files counts for **Lint**. **Typecheck** needs a
    whole-project run, because its gate counts errors in files the change did not touch. ESLint
    without `--max-warnings=0` does not cover the zero-warnings **Lint** gate. A hook that runs tests
    without the coverage threshold does not cover the **Tests and coverage** gate, because
    `{{COVERAGE_CMD}}` subsumes the test run.
  - **Near miss** (same tool, weaker pass condition or narrower scope — including tests run without
    the coverage threshold) → the check would still run twice. Offer the user the one-line hook
    change that makes the hook cover the gate: show the diff, write it only on a yes, never install
    anything. Yes → the gate is covered. No → the gate stays manual, and the
    Step 8 report names the duplicate that remains.
  - A covered gate's bullet is dropped from the injected block. The **Commit** gate below names it
    instead, via `{{HOOK_GATES}}` (gate names) and `{{HOOK_GATE_CMDS}}` (their manual commands, the
    fallback).
  - The **Commit** gate ships only when at least one gate is covered. A hook that runs only checks
    outside this protocol (e.g. a secret scan) changes nothing.
  - **Install probe**: `test -x "$(git rev-parse --git-path hooks)/pre-commit"` — it honors
    `core.hooksPath`. It proves a hook file exists, not what it runs, so the **Commit** gate also
    reads the commit output for the covered gates. At setup, a hook that is configured but not installed in this clone → report
    the install command to the user, never run it. The gate still ships, since its own probe falls
    back to the manual commands.

---

## Mandatory Verification After Code Changes

After any code change, run these checks before presenting the work. All are mandatory unless a step
says otherwise.

> **Exemption:** when changes are **solely** to markdown/docs (`*.md`), skip this protocol — no
> impact on builds, types, or tests.

**While iterating**, run only the checks scoped to the changed packages, their dependents, and the
screens the change touches.

**Before presenting**, run every gate below once in full. Run the lint, typecheck, and test gates
that this block lists last, after the last code edit, including review fixes and edits a later gate
makes. A full run of them before that edit is an iteration check only. The task is not complete
until every gate passes.

- **Lint** — `{{LINT_CMD}}` must pass with zero warnings and zero errors.
- **Typecheck** — `{{TYPECHECK_CMD}}` must exit with **zero errors total**. "Pre-existing" errors
  do not get a pass: if the typechecker reports errors — even in files you did not touch — fix them
  before proceeding.
- **Tests and coverage** — run `{{COVERAGE_CMD}}` once. This one run carries the assertions below.
  Both must pass:
  - **Zero test failures.** Read the printed test counts. Do not read the absence of the word
    "failed" as a pass — a run that executes nothing also shows no failures. Read the command's own
    exit status, not a pipe's. A downstream `grep` or filter can report success for a run that
    failed.
  - **The coverage threshold.** Overall repository coverage must stay at or above
    `{{COVERAGE_THRESHOLD}}%`. `{{COVERAGE_CMD}}` fails the build itself when the total drops below
    the threshold.

  `{{COVERAGE_CMD}}` runs the same tests as `{{TEST_CMD}}` and adds the threshold check. One run
  covers both assertions, so do not also run `{{TEST_CMD}}` on its own. Coverage does not replace
  the test gate. It is the test gate plus one more check, both read from a single run. Run both
  commands only where this repo's own agent instructions record the reason — a coverage command that
  does not run the same tests as `{{TEST_CMD}}`, or instrumentation that changes how the tests
  behave.


  Every new production module or feature gets a co-located test file. A feature added inside an
  existing module counts: new behavior needs new tests, wherever it lands. Tests must cover (1) the
  main business goal, (2) the main user flow, and (3) error/edge cases (failure paths, empty/invalid
  inputs). Updating existing mocks is necessary but **not** sufficient — new logic needs dedicated
  tests. Exempt: pure type-only files, generated code, trivial re-exports, config. New tests for new
  code are necessary but not sufficient either: if the run reports the overall percentage under
  `{{COVERAGE_THRESHOLD}}%`, the gate fails and more tests are needed before proceeding.
- **Regression test for bug fixes** — every bug fix ships a test that **fails before the fix and
  passes after**. Test-first: write the failing test, watch it fail for the right reason, then fix
  the bug and watch it pass. No test, no fix — a fix without a reproducing test does not clear this
  gate. Exempt, and only these: typos in copy, build/CI config, dependency bumps, pure formatting.
  This gate is not covered by the **Tests and coverage** gate's coverage-threshold assertion — a
  bug fixed on an already-covered line does not move the coverage number, so `{{COVERAGE_CMD}}`
  cannot detect a missing regression test. Coverage measures executed lines, not asserted behavior.
- **Code review** — **Exempt:** an integration-only session — a merge, rebase, cherry-pick, or
  revert of already-reviewed work that authored no new lines — skips this gate and only this gate;
  every other gate still runs. Writing one line neither side had voids it. Report the skip with the
  diff proving nothing was authored (`git show --cc --format="" <integration-sha>` for a merge,
  `git range-diff` for a rebase or cherry-pick) **plus** `git diff <integration-sha>..HEAD`, where
  `<integration-sha>` is the merge commit or the replayed tip — that pairing is what proves nothing
  landed after the integration commit, which neither command before it can see. Never skip silently.
  Otherwise run the lenses below in parallel on this session's changes. The **Harness-native code
  review** and **CodeRabbit CLI** lenses run on every change. The **Nuclear structural review** and
  **Security review** lenses run when their trigger fires — see **Conditional lenses**:
  - **Harness-native code review** — invoke your harness's `code-review` skill on every change
    since `{{DEFAULT_BRANCH}}`, committed and uncommitted, untracked files included (Claude Code:
    the `Skill` tool with `skill: "code-review"` and that scope in `args`; a personal
    `code-review` skill, when installed, replaces the bundled one; Copilot CLI: the `code-review`
    skill). Cover
    bugs, security, logic errors, race conditions, unhandled edge cases, and the project's own
    conventions.
  - **CodeRabbit CLI** — `cr review --agent --base {{DEFAULT_BRANCH}}`. Collect every
    `type: "finding"` event; wait for `type: "complete"`. After the prerequisites and before the run,
    run `git add -N -- <file>...` in one call, naming every untracked, non-ignored file this task
    created, so the review sees them. Give exact paths: prefix a path that holds `*`, `?` or `[`
    with `:(literal)`. Run it alone in its own Bash call: chained with other commands, it can match
    a permission deny rule on `git add` flags. When the run ends, `complete` or not, run
    `git reset -q -- <same files>`, because an intent-to-add entry makes `git stash` fail. The add
    and the reset wrap every CodeRabbit run, the re-review of files no lens saw included.
    - **Prerequisites** — `cr` on `PATH` (`which cr`) and authenticated (`cr auth status`). If either
      fails, **tell the user and skip the CodeRabbit CLI lens** — label it `skipped (CodeRabbit
      unavailable)`; never skip silently.
    - **New files: named only** — of the untracked files, only those named with `git add -N` leave
      the machine. Tracked and staged changes since `{{DEFAULT_BRANCH}}` upload too.
      `--include-untracked` uploads every untracked file that is not gitignored, so never add that
      flag. Never `git add -N` a secret or `.env` file.
    - **Coverage check** — compare the `reviewedFiles` list in the `complete` event with the files
      that ship:
      `{ git diff --name-only --diff-filter=d $(git merge-base {{DEFAULT_BRANCH}} HEAD); printf '%s\n' <same files>; } | sort -u`,
      where `<same files>` are the paths named in the `git add -N` call, without a `:(literal)`
      prefix. Named no file → drop the `printf` term. Any file missing from `reviewedFiles` → label
      the lens `partial (missed: <files>)`. Never report a partial run as 0 findings. List every
      other untracked file
      (`git ls-files --others --exclude-standard`, run after the reset) as `not uploaded: <files>`,
      never as missed. Never `git add -N` a file only to clear a `partial`.
  - **Nuclear structural review** — if the `code-review-nuclear` skill is available, spawn a
    subagent that runs it on this session's diff (Claude Code: `Agent` tool → a subagent
    whose prompt invokes the skill against `{{DEFAULT_BRANCH}}...HEAD`). Structural /
    maintainability "code judo" only — NOT correctness, security, tests, or lint (the
    **Harness-native code review** lens and the **Lint**, **Typecheck**, **Tests and coverage**, and
    **Regression test for bug fixes** gates cover those). Its findings go through
    the triage step below like every other lens. A simpler structure in changed code counts as
    relevant. A broad rewrite is **Bigger than the change under review**. If the skill isn't
    available, **tell the user and skip the
    nuclear structural review lens** — label it `skipped (nuclear review unavailable)`; never skip
    silently.
  - **Security review** — if your harness provides a security-review capability (Claude Code:
    the built-in `/security-review` skill; Copilot CLI: its built-in security review), spawn a
    subagent that runs it against `{{DEFAULT_BRANCH}}...HEAD`. Vulnerability classes only —
    injection, XSS, SSRF, hardcoded secrets, IDOR, auth bypass, unsafe deserialization, and path
    traversal. Structural and correctness concerns belong to the **Harness-native code review** and
    **Nuclear structural review** lenses, not here.
    - If your harness provides no security-review capability, **tell the user and skip the security
      review lens** — label it `skipped (security review unavailable)`; never skip silently.
  - **Conditional lenses** — the **Nuclear structural review** and **Security review** lenses run
    only when the change set calls for them. Decide from the change set's file list before you
    launch anything. The **Security review** lens fires when the change touches auth or sessions, an
    API route or other request handler, DB access or the schema, a queue, outbound HTTP, secrets or
    env handling, user-supplied content rendered into HTML or email, a dependency, or deploy config.
    The **Nuclear structural review** lens fires when the change adds a production module or
    restructures existing ones — not for an edit inside existing functions. Unsure → the lens runs.
    Report a lens that did not fire as `n/a (trigger not met: <one-line reason>)` — never omit it.
    The **Harness-native code review** lens covers security on every change, so a Security review
    `n/a` is never zero security review.
  - **Merge** — wait for **every lens** to finish — a `skipped`, `n/a` or `partial` lens still
    counts as done — then deduplicate findings across them and present one combined "Code review
    findings" section.
  - **Triage before you fix — relevance decides, not severity.** Judge every merged finding on its
    own before you change anything. Relevance is the gate. Severity sets the order of the work; it
    never decides whether a finding gets fixed.
    - **Relevant** → fix it, whatever its severity. A finding its lens rated low — `minor`,
      `trivial`, or below — that is correct and in scope gets fixed like any other. **A low severity
      is never a reason to leave a real defect.**
    - **Not relevant** → reject it, and state the reason. A finding is not relevant when it is wrong
      about the code or the tooling, when it points at code this session did not change and the
      change did not make it wrong, when it contradicts a documented project convention or a
      decision the user already made, when it is taste with no defect and no convention behind it
      (a **Nuclear structural review** finding that simplifies changed code is never taste), or when
      the merge missed it as a duplicate. Verify a finding that contradicts a command you
      have actually run — a `--help` output or a successful run beats a reviewer's recollection of a
      tool. Never turn a working command into a broken one. Rejecting is your call; do not queue
      rejections for the user to clear.
    - **Changes what a rule requires** → never apply it on its own, at any severity. Draft the
      wording, show it, ask. This covers a policy number — a threshold, a budget, a retry limit, a
      coverage percentage — and any finding that adds, removes, weakens, or re-scopes a rule. A
      factual defect is different and gets fixed: a broken command or flag, a dead link, a reference
      to something absent, a typo.
    - **Bigger than the change under review** → state the finding with the fix you propose, and ask.
      A relevant finding never grows into a broad refactor, a new dependency, or a change to a
      public interface without approval.
    - **Ambiguous** → ask. A rejection needs a reason you can state. With no reason either way, the
      finding is not rejected.
    - Fix findings from every other lens first, highest severity first, then the **Nuclear
      structural review** findings. Then run the lint, typecheck, and test gates in full,
      per the **Before presenting** rule.
    - Report every finding with its verdict — `fixed`, `rejected (reason)`, or `waiting on you`.
      State a rejected or deferred finding as a plain finding in the report. Never collect one into a
      queue, and never offer to file it as a tracked entry.
  - **The review runs once per task.** Every lens runs one time, on one tree. After the fixes
    land, run the lint, typecheck, and test gates in full, per the **Before presenting** rule —
    never a lens outside the exception below, and never this gate. A finding that would need a
    review of the fix to surface is reported to the user, not chased with another pass. A fix you
    are not confident in is reported instead of applied.
    - **Exception — files no lens saw.** A file added or changed after the lenses ran was never
      reviewed, unless its only post-lens change is a fix of a triaged finding or a later gate
      of this protocol wrote it. Before commit, run the CodeRabbit CLI lens, with its coverage
      check, and the Harness-native code review lens once more, and triage only their findings
      on those files. CodeRabbit unavailable → list those files as unreviewed in the report.
- **Docs & instructions alignment** — before marking the task done, check whether this session's
  changes made any documentation stale:
  - **Project docs** (`README.md`, `docs/`, `ARCHITECTURE.md`, other human-facing docs) — stale
    docs are part of the change, like a failing test: update them now and list what was updated.
    - Grep the docs for every name this change removed or renamed, such as an env key, path,
      command or flag. Only a history record may keep one: an ADR, a changelog entry, a resolved
      backlog entry, a PRD, a plan.
    - Re-check every sentence of each doc paragraph you edit against the new state. Never carry a
      sentence forward unread.
    - Outside history records, describe current state only. Put a migration or upgrade step in the
      commit or PR body or a changelog entry, never in a current-state doc.
  - **Agent instructions** (`AGENTS.md` / `CLAUDE.md` and any rule files they link) — draft the
    updated wording and **ask the user** before applying. Never silently edit instruction files.
  - **Scope check on the agent instructions.** When this session added anything to that file,
    confirm every added line is a directive or a read-first pointer, per the scope block at the top
    of it. Imperative wording is not enough — a body of project knowledge does not belong there
    however it is phrased. Anything that fails the check belongs in its owning document
    (`README.md` / `ARCHITECTURE.md` / `docs/adr/`, per the scope block's own table and its
    fallbacks). **The bullet above governs the move:** draft the relocation — what moves, to which
    file, and the pointer left behind — and **ask the user** before applying it. Never cut content
    out of an instruction file on your own. Report the check every time — `passed`, `moved (<what,
    to where>)`, or `declined (<what the user kept>)`.
    **This check overrides the markdown-only exemption above.** A session that touches only `*.md`
    is exactly how documentation reaches an instructions file, so the check runs whenever this
    session changed the agent instructions, whether or not it changed code.
  - Nothing stale → say so explicitly in one line; do not invent updates.
- **User scenarios in sync** — every user-visible change ships a matching scenario in the BDD
  scenario doc named by the `## User Scenarios` section of these instructions. A change is
  user-visible when it alters a page, an endpoint's response, a flow, a business rule, an
  entitlement, an email, or an error a user can see. Add or update the scenario, point its
  `Verified by:` line at a real test file, and sync its row in the Coverage Matrix. **This gate
  binds exactly like the test gate: an unsynced scenario doc means the task is not done.** Never
  present the work as complete while the doc is stale, and never defer the scenario to a follow-up.
  Report it every time — `passed`, `failed (what is missing)`, or `n/a (not user-visible)`. There
  is no silent skip. Unsure whether a change is user-visible → treat it as user-visible; a
  redundant scenario costs less than a coverage hole.
- **Design in sync** — every UI change matches the design file named by the `## Design` section of
  these instructions, the source of truth for how this app looks. A UI change alters styles,
  tokens, theme, component markup or layout, fonts, icons, or visual assets. A copy-only change is
  not a UI change. Use only the values the design file names, and reuse the components it lists. A
  change that adds or changes a visual decision updates the design file in the same change. **This
  gate binds exactly like the test gate: a stale design file means the task is not done.** **This
  gate overrides the markdown-only exemption above when this session changed the design file** — a
  design-file-only change (for example a token value) can leave code behind it, so check that the
  code still matches. Report it every time — `passed`, `failed (what drifted)`, or
  `n/a (no UI change)`. There is no silent skip. Unsure whether a change is a UI change → treat it
  as one. A redundant check costs less than a stale design file.
- **Backlog sweep** — run the close-only sweep described in the `## TODO / Known issues`
  section of the agent instructions: close the entries this session solved. **This gate overrides
  the markdown-only exemption above** — it survives it, as do the docs-alignment scope check on the
  agent instructions and the Design in sync gate when the design file changed. A docs-only change can
  close a docs-only entry, so the sweep runs on every substantive session, whether or not the
  session touched code. **Closing an entry requires evidence the defect no longer reproduces** — a
  re-run, a passing check, a confirmed absence — never close on "looks fixed". Closing is not
  approval-gated. The evidence is the check. Report one line either way: which entries you closed,
  or that you closed none.
- **Commit** — the pre-commit hook runs {{HOOK_GATES}}, so do not run them by hand unless the
  fallback below applies. After every gate above passes: on the default branch, create a feature
  branch first. Then stage only this task's files and commit locally, hooks on, never
  `--no-verify`. The hook's pass is these gates' pass. A hook failure → fix, re-stage, commit
  again. Fallback: the hook is not installed
  (`test -x "$(git rev-parse --git-path hooks)/pre-commit"` fails), or the commit output does not
  show {{HOOK_GATES}} ran → run {{HOOK_GATE_CMDS}} by hand.

If any check fails, fix and re-run. These gates are mandatory for every code change.

---

**Note for skill user**: Substitute `{{LINT_CMD}}`, `{{TYPECHECK_CMD}}`, `{{TEST_CMD}}`,
`{{COVERAGE_CMD}}`, `{{COVERAGE_THRESHOLD}}`, `{{DEFAULT_BRANCH}}`, `{{HOOK_GATES}}`,
`{{HOOK_GATE_CMDS}}` from detection. Drop any gate whose tool is absent. The **Commit** gate ships
only when the **Pre-commit hook coverage** rules in the detection section mark at least one gate
covered, and that covered gate's own bullet is dropped when it ships. It stays the last bullet, so
the tail gates appended in SKILL.md Step 6b land above it, not below it.
The **Tests and coverage** gate drops in full when no test framework exists at all —
a repo with no tests has nothing to run and no coverage number to gate on. When a test framework
exists but no coverage tool is chosen yet, inject the gate's **degraded form** from the stack
detection section above — zero failures only, run via `{{TEST_CMD}}` alone. The **Regression
test for bug fixes** gate degrades on its own
path, not with the test gate: **enforced** in a source repo with a test framework; **kept
as dormant, unenforced prose** in a source repo without one (it sets the intent and pairs with the
`references/test-setup.md` offer, and since it carries no command there is nothing empty or guessed
to inject — same class as the tool-agnostic code review and docs gates); **dropped** only in a
config / no-source repo, alongside the test and coverage gates. If the project has no
lint/typecheck/test tooling, keep code review and docs & instructions alignment, plus the regression
gate as dormant prose **when the repo has source code** — that path keys off source, not tooling. A
source repo with no tooling keeps code review, docs & instructions alignment, and the dormant
regression gate. A config / no-source repo keeps code review and docs & instructions alignment only.
Append to whatever remains: *"No automated lint/typecheck/test gates were detected for this repo.
Add them here when build tooling lands."* If a source repo has a test framework but no coverage
tooling, the skill wires `{{COVERAGE_THRESHOLD}}` once coverage tooling is chosen — see
`references/test-setup.md`. The
**Security review** lens ships only when the security review module is selected in Step 4; when it is
not, omit that lens bullet. The **Conditional lenses** bullet ships when the **Nuclear structural
review** lens or the **Security review** lens ships; drop the sentence that describes a lens which
did not ship, and drop the whole bullet — and restore the plain *"Otherwise run **every lens below**
in parallel on this session's changes:"* sentence — when neither ships. The **integration-only
exemption** on the **Code review** gate ships with that gate and is dropped with it — a repo that
does not get the code review gate does not get the exemption either. The **User scenarios in
sync**, **Design in sync**, and **Backlog sweep** gates are similar but strictly stronger: no tail
gate carries a `{{...}}` placeholder either, but selection alone is not enough to ship one. Each
references something installed by something else in this skill — the BDD scenario doc from
`setup-user-scenarios`, the `DESIGN.md` that SKILL.md Step 5b writes or keeps, the `## TODO /
Known issues` policy from `setup-todo-backlog` — so each is **appended in SKILL.md Step 6b after
its own source lands**. Do not inject a tail gate here with the other gates, or a repo whose
source did not land ends up with a mandatory gate pointing at something that does not exist.
Append them last, in the order written above, so a repo appends only the tail gates that qualify.

**Version / drift.** This block's version is recorded by the versioned provenance note the skill
stamps (SKILL.md Step 5.6), not by a marker inside the block. On re-run upgrade mode (SKILL.md Step
1), when the stamped version is older than the current **Skill version**
(`references/baseline-checklist.md`), refresh a drifted injected block by diffing it against this
current template — diff-and-ask, preserve local edits, never clobber.
