# Verification phases

- `rules/general.md` `# IMPLEMENTATION VERIFICATION PROTOCOL` holds the critique, safe-check and report lines. They bind here too.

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
- A created or edited skill → also run the `claude-api` skill with `args: "prompt-audit"`. Scope it to that skill's folder, each file read whole.
  - Pass the subcommand bare. It routes by an exact match, so name the scope in the request, not in `args`.
  - Let it infer its target model, and state that assumption in the report. Never pin a model id.
  - Expect it missing from the skills folder. Claude Code ships it inside the CLI, so invoke it and see.
  - It sends no content to a third party, so it needs no egress check.
  - Fix its factual findings. Its proposed diff is a draft. Never apply a finding that changes what the skill requires. Draft it, show it, ask.
  - No `claude-api` skill on the agent → report `skipped (prompt-audit unavailable — no claude-api skill)`. Never hand-roll a substitute.
- Present each finding and what you did with it.

**Phase 4: End to end.** Before you report any task done, run its changed behavior once, end to end, as its user would.

- Fix each defect the run finds that no ask-first rule gates. Flag the rest.
- Apply it to every task with an observable outcome: code, config, a script, a skill, a rule, a workflow.
- Read-only work is exempt from the end-to-end run, not from the critique line in `rules/general.md`.
- Pick the domain's own check: a command, the test suite, a browser, a phone simulator.
- A rendered UI changes and a safe local fixture-data render exists → also screenshot each changed view, at desktop and mobile width when responsive.
- Save screenshots to `$(git rev-parse --git-path ui-screenshots)/`, or to the scratchpad outside a git repo, and copy in any screenshot a tool saved elsewhere.
- Before the first screenshot of a task, move files already in that folder into its `stale/` subfolder.
- Screenshots never block done.
- Never touch real user data, send a message, write to an external service, or run a destructive, paid or other production action.
- Check a skill, rule or instruction file with a fresh agent on a sample request within these safe checks.
- Only an unsafe check exists → do not run it. Report `e2e: n/a (unsafe, <what stays unverified>)` and hand the user the exact command.
- Took screenshots → add a `screenshots:` line with each path.
