# ship-pr: return to the default branch after the PR opens

- Each Phase 3b block (GitHub, GitLab, fork fallback) ends by checking out the default branch again, when the run started on it. The branch name comes from the existing detection, so `main`, `master` or any other name works.
- A run that started on a feature branch stays there. The default branch checked out in another worktree, or a failed checkout, leaves the tree on the PR branch with a note or a `WARN:` line. The ship never fails because of it.
- Phase 4 reports a new `checkout:` line. Version 2.8.
- Why: a ship from a long-lived checkout, such as a skills repo linked into the agent's skills folder, left it on the unmerged PR branch, so every session ran unmerged skills until someone switched back by hand.
