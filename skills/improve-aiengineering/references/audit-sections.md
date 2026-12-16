# Audit sections

- Shared brief
- 1. Codebase as memory
- 2. Hands and eyes
- 3. Formal verification targets
- 4. Agent rules and skills
- 5. Feedback loop

Sections 1 to 4 go to subagents. The main session writes section 5 from their results.

## Shared brief

Copy this text into every subagent brief. Fill each placeholder. Then add the full text of the section.

---

Do not edit files. Write no file. Install nothing. Send no repo content over the network. Never read `.env` files, credential files or key files. You are a read-only auditor. Other auditors look at the same repo from other angles in parallel. Stay on your section and go deep.

### Goal

Find what stops coding agents from shipping high-quality software in this repo without a human who watches each attempt.

### Repo

{REPO_PATH}

### Context

{CONTEXT_BLOCK}

### Inverted pyramid of constraints

Put each recommendation at the highest level that can hold it. The strongest level is first.

1. Codebase architecture and APIs. Make the right approach natural and the wrong approach hard or impossible to express.
2. Static analysis, types, linters and CI gates. Reject precisely defined anti-patterns mechanically.
3. Agent rules and skills. Advisory prose, for real judgment calls only.
4. Human review comments. Never leave a recurring correction here.

### Rules

- Cite a file path with line, a count, a commit sha or a command with its output for each finding.
- A finding with no evidence gets the label "unverified". Never state it as a fact.
- Quote short. Never paste whole files.
- Never give generic advice. Name the file, rule or command that the recommendation changes.
- Keep your report under 900 words. Put the strongest findings first.

### Your section

{SECTION_TEXT}

---

## 1. Shape the codebase agents inherit (codebase as memory)

### Inspect

- Viral anti-patterns. Search for lint, compiler and type suppressions, legacy workarounds, and error-prone APIs that agents are likely to copy and spread.
  - Suppression markers include `eslint-disable`, `@ts-ignore`, `@ts-expect-error`, `#[allow(...)]`, `# noqa` and `type: ignore`. Also search for the markers of the repo's other languages, such as `//nolint`, `@SuppressWarnings`, `# pylint: disable` and `rubocop:disable`.
  - Also search for blanket or swallowed error handling and coverage exclusions, such as `except Exception`, an empty `catch`, `# pragma: no cover` and `/* istanbul ignore */`.
  - Count with `git grep -n -E '<markers>'`. Group the hits by marker and by top directory.
  - For each large group, find the oldest example that the rest copies.
- Recent mistakes, traced to their source. Use the mistakes from the context. Absent → use the recent reverts and fixup commits. For each one, read the neighbor files that an agent read before the change. Name the existing pattern or API that led the agent astray. Target that root example before you add any new instruction.
- Foundational cleanups. Name the top 3 to 5 old patterns that a senior engineer with a week free of features would delete, replace with a cleaner API, or ban with a new lint or CI rule.

### Evidence for each finding

- Suppressions: the count per marker and per directory, plus 2 or 3 `file:line` examples.
- Mistakes: the commit sha, the files it touched, and the `file:line` of the root example.
- Cleanups: the `file:line` of the old pattern, its count of copies, and the API or rule that replaces it.

### Output

- A suppression table: marker, count, top directories.
- A list of traced mistakes: commit, root example, fix at the highest pyramid level.
- The cleanup shortlist: pattern, evidence, replacement, pyramid level, effort (small, medium or large).

## 2. Give agents hands and eyes (self-verification)

### Inspect

- Runtime feedback. Find where agents are a "brain in a vat": they can edit code and guess, but they cannot start the software, reach the changed behavior and observe real results.
  - Look for run scripts, dev servers, container files, seed data, fixtures, test harnesses, end-to-end tools, CLI entry points, log output and health checks.
  - Run nothing that writes state, starts a long-running server or installs a dependency. Read the scripts instead.
- One concrete verification path. Pick one high-churn feature or subsystem from the context. Specify how an agent that does not know the repo can:
  - start the app reliably,
  - go directly to the feature (a route, a URL, a CLI subcommand, a fixture or a test entry point),
  - capture evidence that a reviewer can check.
  - Prefer a small driving CLI and a short feature and entry-point map over long prose instructions.
- Evidence that fits the domain. Specify what counts as convincing proof in this repo, not only "unit tests passed".

| domain | convincing evidence |
|---|---|
| Web or UI | User-flow video or screenshots, and performance traces |
| Compilers and pipelines | Golden input and output fixtures |
| Distributed services | Post-deploy telemetry and observability queries |

### Evidence for each finding

- The file path of each run, test or debug entry point, or a note that none exists for that surface.
- For the chosen feature: its churn count or fix commits, and the `file:line` of its entry point.

### Output

- A list of surfaces where agents are blind, each with the missing feedback.
- The verification path: run command, direct entry point, evidence artifact, and the driving CLI or feature map to add.
- The evidence standard for this repo's domain.

## 3. Select formal verification and property-testing targets

### Inspect

- State-heavy user flows where subtle bugs pass ordinary unit tests: sync, notifications, billing, auth and distributed workflows.
- Intricate core algorithms: parsers, schedulers, diffing, pricing, permission checks, and similar.
- Signals: state enums and status fields, retries, queues, locks, timers, caches, idempotency keys, concurrency primitives, and fix commits that repeat in the same files.
- Skip simple CRUD or UI code, where lints, unit tests and runtime checks cost less.

### Propose

For the best 1 or 2 candidates, propose a layered verification approach that fits the stack:

| layer | tools |
|---|---|
| Property-based testing | The property-testing library of the stack |
| State machines and async flows | TLA+, Alloy or P |
| Rust | Kani or Verus |
| C | CBMC |
| Core algorithms | Dafny, or Lean, Rocq or Isabelle |

- Name the invariants and properties to check, in plain words.
- Note where a visual statechart, drawn from the user's point of view, makes the behavior easy for engineers to review next to runtime artifacts.

### Evidence for each finding

- The `file:line` of the state logic or algorithm.
- The states and transitions found, and the fix commits in that area.

### Output

- The candidate list with the reason each one is hard to test with unit tests.
- For the best 1 or 2: the layers, the properties, the statechart note, and the effort.
- The areas you skipped, with the reason.

## 4. Audit and ablate agent rules and skills

### Inspect

- Read every agent instruction file: `AGENTS.md`, `CLAUDE.md`, `.cursor/rules`, skills folders, and prompt docs. Also read `.github/copilot-instructions.md`, `GEMINI.md` and other agent files that exist.
- Flag each instruction that:
  - is stale,
  - contradicts another instruction,
  - points to deleted code, a missing file or a command that does not exist,
  - repeats a constraint that types, linters, hooks or CI already enforce.
- Check each path and command that an instruction names. Confirm that it exists.
- Separate the rules to promote up the pyramid (into an API refactor or a lint or CI rule) from the rules that truly need prose.
- Pick 1 to 3 rules with a high cost or a doubtful value. Propose a concrete ablation test for each: representative tasks, run with and without the rule, to measure whether the rule improves the output. Without a measurable gain, declare bankruptcy and delete the rule.

### Evidence for each finding

- The instruction file and line, quoted short.
- For a stale or broken rule: the missing path or the failing command.
- For a duplicate rule: the `file:line` of the lint, type, hook or CI config that already enforces it.

### Output

- A table of flagged instructions: file and line, problem, evidence, action (delete, promote or keep).
- The promotion list: rule, target pyramid level, mechanism.
- The ablation tests: rule, tasks, metric, decision rule.

## 5. Propose one small feedback loop with high trust

The main session writes this section from the results of sections 1 to 4.

### Design

Design a minimal, observable end-to-end loop for this repo. Choose one of these shapes:

- A triage-to-evidence loop. It takes in bug or feedback reports. An agent reproduces each one with the verification harness from section 2, proposes a fix with evidence that a reviewer can check, and checks the signals after release.
- A narrow autonomous lane on one low-risk internal tool or bounded subsystem. Agents carry the work end to end, through release.

### Meta-loop

Define how recurring agent failures feed back into the repo, so that tomorrow's agents start in a better codebase:

- delete bad examples (section 1),
- tighten APIs and CI checks (sections 1 and 4),
- upgrade verification tools (sections 2 and 3).

### Evidence

- The input source of the loop (an issue tracker, a feedback channel, a log query) and its file or config, or a note that none exists.
- The harness and the CI job that the loop uses.

### Output

- The chosen shape, with the reason for it.
- The loop steps, each with its artifact.
- The meta-loop: failure signal, where it lands, which pyramid level it changes.
