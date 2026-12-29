# Add a Verification section to every `/ship-pr` PR

- `ship-pr` now ends each PR or MR body with `## Verification`: each check that ran with its result, and what stayed unverified and why. It goes below a repo template too.
- The ship stops when the section is missing. A new push to an open PR adds the section as a comment.
- `rules/git-ship.md` allows the section in a description. A test plan stays opt-in.
- Why: a required record makes the agent state each check or admit it skipped one.
