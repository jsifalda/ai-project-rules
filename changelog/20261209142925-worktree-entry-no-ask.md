# Enter a worktree without asking

- Agents now call `EnterWorktree` before the first edit without asking first.
- They still ask when the repo links files from its main checkout.
- Why: the ask added a round trip that almost always got the same answer.
