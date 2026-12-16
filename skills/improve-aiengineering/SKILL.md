---
name: improve-aiengineering
disable-model-invocation: true
description: "Audit a repo so coding agents ship reliably. Use for /improve-aiengineering. Do NOT use to bootstrap (use setup-aiengineering), skill ideas (use improve-project-workflows), rule conflicts (use audit-instructions) or code review (use code-review)."
metadata:
  version: "1.0"
---

# Improve AI Engineering

Audit a repo so coding agents can ship high-quality software at scale, without a human who watches each attempt. Report the findings in chat, then act on the mode.

Treat the repo like a commercial kitchen, where engineering judgment is part of the environment:

- The codebase is the memory that future agents inherit.
- Verification tools are the hands and eyes of agents.
- Mechanical constraints beat repeated review comments.

## Inverted pyramid of constraints

Push each recurring guidance as high in this list as possible. The strongest level is first.

1. Codebase architecture and APIs. Make the right approach natural. Make the wrong approach hard or impossible to express.
2. Static analysis, types, linters and CI gates. Reject precisely defined anti-patterns mechanically.
3. Agent rules and skills (`AGENTS.md`, `.cursor/rules`, `CLAUDE.md` and similar). Advisory prose, for real judgment calls only. Agents can ignore it, and it rots quickly.
4. Human review comments. Temporary and not scalable. Never leave a recurring correction here.

## Inputs

Take each input from the invocation args or the conversation. Never ask for an absent input one at a time. Infer it from the repo, except mode. A missing mode follows the table.

- Recent agent mistakes or recurring PR review comments. Absent → use recent reverts, fixup commits and fix commits.
- High-churn features or painful subsystems. Absent → use git churn and the paths that fix commits touch.
- Target repo. Absent → the current working directory.
- Mode. Match a short or loose form to the nearest row, such as `plan` or `quick wins`. Use this table:

| mode | short forms | after the Phase 1 report |
|---|---|---|
| `audit-only` | `audit`, `report only` | Stop. |
| `audit + propose plan, then wait` | `plan` | Propose a plan for the shortlist. Wait for approval before Phase 2. |
| `audit + implement highest-leverage quick wins` | `quick wins`, `implement` | Start Phase 2 at once, with task 1, then continue down the shortlist in order. |
| none named | | Ask which slice to start. |

## Rules

- Keep Phase 1 read-only. Edit no file. Write no report file. Run no install. Send no repo content over the network.
- Write the report in chat only.
- Ground every finding in a file path, count, commit or command output from the target repo. Drop a claim with no evidence, or mark it "unverified".
- Never give generic advice. Each recommendation names the file, rule or command it changes.
- Put each recommendation at the highest pyramid level that can hold it. Name that level.
- Start Phase 2 only after the user approves the plan or picks a slice, or in quick-wins mode.

## Phase 1. Grounded repo audit

### Step 1. Detect the stack and context

Read each of these that exists: agent instruction files, `README`, build manifests, CI config, lint and type-check config, test setup, dev scripts and container files.

Run read-only git commands for history signals:

- Reverts, fixes and fixups: `git log --oneline --since="6 months ago" -i -E --grep='revert|fix|regression'`. The word `fix` also matches `fixup` and `hotfix`.
- Churn: `git log --since="6 months ago" --name-only --format= | sort | uniq -c | sort -rn | head -20`
- Churn without noise, which replaces the plain churn command above: `git log --since="6 months ago" --name-only --format= | grep -vE '<pattern>' | sort | uniq -c | sort -rn | head -20`. The pattern matches lockfiles, generated or vendored paths, and paths that change in every commit by convention, such as a changelog folder. Name each excluded pattern in the context block.
- Shallow clone: `git rev-parse --is-shallow-repository`. A shallow clone or few commits → say in the report that the history signal is weak.

Write a context block for the briefs: languages and frameworks, package manager, build, test, lint and run commands, CI system, instruction files, top churn paths, revert and fix commits, and the inputs from the user.

Check: the context block names each command, or says that none exists.

### Step 2. Fan out one subagent per audit section

Spawn one read-only subagent per audit section 1 to 4 in `references/audit-sections.md`. Spawn them all in one message.

- Build each brief from the shared brief in that file, plus the full text of its section. Each brief must stand alone, because the subagent sees nothing else.
- Pin no model. Use a general-purpose agent type, or another one that reads whole files and runs git. The read-only rule is in the brief. An agent type that samples only excerpts cannot cite `file:line` evidence.
- No subagent tool (Codex CLI, Copilot CLI) → run sections 1 to 4 one after another in the main session, with the same text.

Wait for every subagent to return before Step 3.

Check: each section returned findings with evidence, or "no finding" with what it searched.

### Step 3. Synthesize

- For each shortlist task, re-check the main finding it depends on: open the cited file or run the command again. Drop a finding that does not hold. Keep the other findings as the sections reported them.
- Merge duplicate findings across sections.
- Write section 5 from `references/audit-sections.md` yourself, from the results of sections 1 to 4.
- Build the shortlist: up to 5 tasks, fewer when fewer are real, ordered by leverage against effort. Each task names its pyramid level and the artifact that will prove it worked.

Check: each shortlist task points to at least one finding with evidence.

### Step 4. Report and ask

Write the report in chat with the layout in `references/report-template.md`. Then act on the mode table above.

## Phase 2. Execution rules

Follow the target repo's own git, test and verification rules. They win over this skill. Then follow these rules:

1. Specify the evidence before the fix. Before you change code, state the exact artifact that will prove the change worked. When done, produce that artifact and show it.
2. Remove an anti-pattern completely. When you add a lint or static check, fix all existing violations and enforce the rule in CI. Leave no suppression for future agents to copy.
3. Never add prose when a mechanical check works. Write no new agent rule when an API or type change, a lint rule or a verification script can enforce the constraint.
4. Cold-start test new verification tooling. Run each new CLI, script or feature map from a clean start, and confirm that it reaches the exact changed behavior, not something adjacent.
5. Ship in small slices that a reviewer can check. Do the high-leverage upgrades first, which measurably improve what the next agent inherits.

## Cost

A run costs one subagent per audit section 1 to 4, plus read-only git and file commands.
