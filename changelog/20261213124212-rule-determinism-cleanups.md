# Clean up rules found by the rule determinism audit

- `git-ship.md`: a `CLAUDE.md` rule in the user's own repo now counts as the explicit instruction to push to its default branch. Force-push, branch delete and history rewrite still need a chat instruction.
- `git-ship.md`: dropped the worktree git clause about a guard that no host runs.
- `coding.md`: reworded the `ts-ignore` rule to "never add", so an existing suppression is kept.
- `general.md`: removed a worktree line that the trigger table already covers.
- `builder.md`: dropped the "otherwise native fetch (not axios etc.)" clause, because `coding.md` already says to use `fetch` and never `axios`.
- Why: cleanups that the rule determinism audit found. The new `CLAUDE.md` push rule in `git-ship.md` is narrow, so a cloned repo cannot pre-authorize a destructive git action.
