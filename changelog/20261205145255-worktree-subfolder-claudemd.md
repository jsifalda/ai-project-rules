# Load a subfolder's CLAUDE.md after worktree entry

- Agents now load the instructions of their working subfolder after they enter or start in a worktree.
- Why: a worktree session starts at the worktree root, so a subfolder `CLAUDE.md` loads only on the first file read there, and a new worktree does not get the gitignored `CLAUDE.local.md`.
