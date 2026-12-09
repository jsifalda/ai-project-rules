# Enter a worktree without asking

- Agents now call `EnterWorktree` before the first edit without asking first.
- They still ask when the repo links files from its main checkout.
- They also ask when the change needs uncommitted work, unpushed work or a non-default branch, to match the worktree gate.
- Why: the ask added a round trip that almost always got the same answer.
