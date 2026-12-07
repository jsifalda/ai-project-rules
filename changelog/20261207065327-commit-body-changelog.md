# Commit body carries the changelog entry

- git-ship.md gets a `## Commit body` section: a repo with no `changelog/` folder puts the changelog entry (what, why, new dependency) in the body of each qualifying commit.
- ship-pr reads that section instead of its own body rule.
- Why: repos without a changelog lost the why of each change. The rule works with or without `/ship-pr`.
