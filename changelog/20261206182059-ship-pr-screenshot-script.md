# ship-pr: shared screenshot script, rule to open every PR with ship-pr

- New `skills/ship-pr/scripts/pr-screenshots.sh` uploads images from any folder and prints the `## Screenshots` section. Phase 3b calls it instead of inline code. Any agent can run it alone on an open PR.
- The script refuses a public repo, or one with unknown visibility, unless `--public-ok`. The Phase 3b blocks pass it through `SHOT_FLAGS`.
- Phase 2 adds `Screenshots: n/a (<reason>)` for a UI diff with no image, and says to copy images that a tool saved elsewhere into `ui-screenshots/`.
- Invocation entry point 3: an instruction file, job brief or schedule prompt that says to open the PR with `/ship-pr`. Version 2.9.
- `rules/git-ship.md`: open every PR or MR with `/ship-pr`, a repo rule that forbids it wins. Draft work runs `gh pr ready --undo` after it.
- `rules/general.md` Phase 4: copy a screenshot saved elsewhere into the ui-screenshots folder. Other lines shortened so the file does not grow.
- Why: an agent opened a UI PR with `gh pr create` and no screenshots. Only ship-pr embedded them, and only from one folder that the browser tool could not write to.
