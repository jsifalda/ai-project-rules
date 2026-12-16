---
name: investigate
description: >-
  Read-only investigation of a question or problem that changes nothing, verifies findings with a command, and reports the answer with evidence. Use for /investigate. Do NOT use to fix or plan a change, or for history (use why).
disable-model-invocation: true
argument-hint: "[question or problem to investigate]"
metadata:
  version: "1.3"
---

# Investigate

Task: $ARGUMENTS

## Scope

- No arguments: investigate the last problem in the conversation.
- Rationale or design-history question: suggest `/why`.

## Rules

- Change nothing, with any tool. Make no edits to source or config files. Make no version-control writes, installs, migrations, DB writes or remote writes.
- Write only to build or test artifacts the project ignores, or to a scratch or temp directory.
- A step needs a change: stop and name the change. Never apply it. Report what you have so far, then ask whether to proceed.
- Stacked with a skill that plans or ships: stay read-only until the user approves that skill's plan, or approves its first change when it has no plan.
- Before that approval, the only write beyond those above is its plan file. After it, that skill's rules govern.

## Verify

- Form a hypothesis per question.
- Run the command that can disprove it: tests, builds, reproductions, read-only queries.
- Never run a test or command that writes to a database or a remote service, local dev DB included.
- Cannot tell whether a command writes: treat it as writing.
- No safe command can test a finding: mark it `unverified` and name the exact command that would.

## Report

- Give the answer first.
- Then list findings. Give each finding its command, an output excerpt, `verified` or `unverified`, and confidence.
- Then list open questions.
- Then list every path your commands wrote to, or "none".
