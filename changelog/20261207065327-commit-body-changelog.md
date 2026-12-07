# Commit body carries what and why

- git-ship.md gets a `## Commit body` section: each qualifying commit gets a body of bullets (what was done, why, new dependency, 80 words max), in every repo.
- ship-pr reads that section instead of its own body rule.
- Why: commits lost the why of each change. The rule works with or without `/ship-pr` and does not depend on a repo's changelog setup.
