# CodeRabbit lens stages new files by name

- The `setup-aiengineering` CodeRabbit CLI lens now runs `git add -N` on each new file of the task and drops `--include-untracked`.
- Why: `--include-untracked` uploads every untracked file that is not gitignored, such as scratch files, exports and logs. Named files send only what the task names.
- After the review, the lens resets those entries, because an intent-to-add entry makes `git stash` fail.
- Verified with cr v0.9.8 and git 2.54: after `git add -N new.ts`, `cr review --agent --fresh --base main` listed `reviewedFiles: ["new.ts"]` and skipped an unnamed untracked file.
- Skill version is now v22 (metadata 1.8).
