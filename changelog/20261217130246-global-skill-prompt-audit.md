# Run prompt-audit on every created or edited skill

- Added the `claude-api` prompt-audit step to Phase 3 of `rules/verification.md`, for every created or edited skill in any folder
- Trimmed the prompt-audit lens in `CLAUDE.md` to a pointer to that rule, and kept this repo's own fire and scope rules
- Why: the audit ran only inside the instruction repos and `/create-skill`, so skills made elsewhere skipped it
