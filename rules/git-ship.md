# Git, commits, merge requests

## Ask first, every time

- Without an explicit chat instruction, never force-push, delete a remote branch or tag, push to a default or protected branch, or rewrite pushed history.
- Treat a `CLAUDE.md` rule in the user's own repo that pre-authorizes a non-force push to its default branch as the explicit instruction.
- Without an explicit chat instruction, never run `glab mr close`, `mr delete`, `mr merge`, `issue close`, `issue delete`, `repo delete` or `release delete`.
- Stop and state what and why to get that instruction. Never assume it.
- Default to read-only `glab`: `mr view`, `mr list`, `mr diff`, `ci view`, `issue view`. These need no approval.
- Include every file the user names for a PR. Think one should stay out → ask first. Never drop it silently.

## Host-neutral files

- Keep home paths, IPs, host names, bot keys, chat and account ids out of tracked or to-be-tracked files. Use `~/`, env or `<placeholder>`.
- Put host docs in a gitignored `CLAUDE.local.md` beside `CLAUDE.md`, and host config values in ignored env or config.
- Never put a secret there. Confirm `git check-ignore CLAUDE.local.md` first, else add it to `.gitignore`.
- Allow the ids, host names or absolute paths a project `CLAUDE.md` explicitly permits, in that repo only. Every other line here still binds.

## Ranges

- Range a diff or log against `origin/<default>`, never a bare local default branch name.
- Resolve `<default>` from the `ref:` line of `git ls-remote --symref origin HEAD`.
- `origin/<default>` missing → `git fetch origin +<default>:refs/remotes/origin/<default>` first.
- No `origin` remote or no `ref:` line → ask.

## Scope

- Keep each PR or MR to one purpose. Split unrelated changes into separate ones.
- Open a PR or MR for unfinished or paused work as a draft, so no auto-merge job merges it.
- Keep each commit atomic.
- Open every PR or MR with `/ship-pr`, so it gets repo conventions and UI screenshots. A repo rule that forbids it wins.

## Messages

- Use conventional commits: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `test:`, `perf:`, optional `(scope)`.
- Write the subject imperative, 72 characters or fewer, no articles, no trailing period. End it with `, #<task-id>` when one exists.
- Give the PR or MR title the same format. Only subject and title are exempt from the writing-style rules.
- Write the commit body and the MR or PR body in the writing style.
- Follow `## Commit body` for the commit body.

## Commit body

- Apply this section to every commit, with or without `/ship-pr`.
- Write a body for a qualifying commit: a code, config, behavior, structure or dependency change, or a destructive or hard-to-reverse action.
- Skip the body for a typo, reformatting or a scratch note. In doubt → skip the body. Never skip it for a destructive action.
- Write the body as bullets: what was done, why, and `New dependency: <name>` for each one added.
- Keep the body to 80 words, why over how. Never a file list or implementation detail.
- Use the subject as the title. Never repeat it in the body.
- Write one body per commit, about that commit only.

## Descriptions

- Use the commit body verbatim as the description of a single-commit PR or MR.
- Write that body under a `## Summary` heading so it transfers as-is.
- Add nothing else, except the `/ship-pr` screenshots section or line. No test plan, no checklist, unless asked.

## Worktrees (`.claude/worktrees/*`)

- Run git as `/usr/bin/git -C <worktree> ...`.
- Rename a `worktree-*` branch with no upstream to the repo's branch convention before its first push or `/ship-pr`.
- Derive the repo name from `/usr/bin/git -C <worktree> rev-parse --path-format=absolute --git-common-dir` or the remote URL. Never from the worktree folder name.
- Set up a fresh worktree before its first gate, commit or dev server.
- Copy each `.env*` from the main checkout with `cp`, never reading it. Then install the project's dependencies.
- `cd` to the main checkout, then run `/usr/bin/git -C <worktree> worktree remove <worktree>`.

## Worktree entry (Claude Code)

- Prefer a worktree under `.claude/worktrees/` for any change to a git repo.
- Not in one before the first edit → call `EnterWorktree` without asking. Ask first when the repo links files from its main checkout.
- The change needs uncommitted work, unpushed work or a non-default branch → ask before `EnterWorktree`, since a fresh worktree lacks that work.
- Never call it from a subagent or a non-interactive run.
- Entered a worktree from a subfolder → `cd` to its worktree copy and Read each subfolder `CLAUDE.md` on that path, since they load late.
- Entered or started in a worktree → Read each `CLAUDE.local.md` the worktree lacks from the main checkout, root down to your working subfolder.
