# Move verification phases and coding-only rules to on-demand files

- Moved the verification phases out of `rules/general.md` into the new `rules/verification.md`. `general.md` keeps a four-line gate with a wide trigger, plus a wide tier-2 row.
- Moved the coding-only lines and the file length rule into `rules/coding.md`. Moved the host-neutral files rule into `rules/git-ship.md`.
- Moved the 9,500-token cap into `## Budget` of `rules/authoring.md` and removed the "always-loaded summary" exception.
- Why: cut the always-loaded layer of every session. The phases now load on a wide trigger. This is the user's decision of 2026-12-16 and it supersedes the 2026-11-20 revert (commit 2bf5822) of an earlier move.
- Fixed the pointers to Phase 4 in `CLAUDE.md`, `README.md` and `rules/review-tiers.md`.
