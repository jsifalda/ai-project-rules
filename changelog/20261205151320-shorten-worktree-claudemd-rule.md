# Shorten the worktree subfolder CLAUDE.md rule

- Shortened the rule to one sentence under 25 words, as `rules/authoring.md` requires. It requires the same steps.
- Made clear that this rule fires only when an agent enters a worktree from a subfolder. A session that starts in a worktree subfolder already loads its `CLAUDE.md`. The `CLAUDE.local.md` rule still fires on enter or start.
- Why: review found the rule too long, and the earlier entry said "enter or start" for both rules.
