# Add UI screenshot proof to e2e and ship-pr

- Phase 4 in `rules/general.md` now takes desktop and mobile screenshots of a changed UI, when a safe local render with fixture data exists, and saves them to `$(git rev-parse --git-path ui-screenshots)/`. It never blocks done.
- `ship-pr` 2.7 embeds those screenshots in a new PR or MR description: an orphan commit on a `refs/ui-screenshots/` ref on GitHub, the uploads API on GitLab. Every failure is a WARN, never an abort.
- Why: the user gets visual proof to check by hand, and reviewers see the UI change without running the app.
