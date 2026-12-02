---
name: improve-project-workflows
description: "Analyze a repo for custom skill opportunities from git hotspots, change coupling, fixes, reverts, review comments and read-only subagents. Writes no skill or file. Use when the user types /improve-project-workflows, or asks which skills this repo needs, where custom skills would help, or for a skill opportunity audit. Do NOT use to write or edit a skill (use create-skill), to explain how code works (use how), or to audit loaded instructions for contradictions (use audit-instructions)."
metadata:
  version: "1.0"
---

# Improve Project Workflows

Find where custom skills would help in the target repo. Report in chat only.

## Rules

- Analysis only. Write no skill. Write no file in the target repo.
- Offer to save the report only when the user asks for it.
- Never invent a convention. A convention needs a `file:line` or a commit.
- Mark every unsourced claim with "guess".
- The target repo is the current working directory, unless the user names another path. Pass that path to the script with `--repo`.

## Step 0. Read the existing agent instructions

Read each of these that exists in the target repo: `CLAUDE.md`, `AGENTS.md`, `.claude/rules/`, `.claude/skills/`, other skills folders, `rules/`, `agents/`, hook config in `.claude/settings.json`, `.githooks/`, pre-commit config such as `.pre-commit-config.yaml`, and CI config such as `.github/workflows/` and `.gitlab-ci.yml`.

A skills folder with many skills → read only the name and description of each skill. Open a skill body only when a finding touches it.

Keep a list of what they already encode. A later finding that is on this list goes to the "nothing" bucket, or gets the note "already covered" with the source `file:line`.

Check: you can name each instruction file you read, or say that none exists.

## Step 1. Find hotspots and change coupling

Run the bundled script from this skill's base directory:

```bash
python3 "<this skill's base directory>/scripts/git_signals.py" hotspots --repo "<target repo>" --since "12 months ago" --top 15
```

- The script parses `git log --numstat --no-merges` for the window. It ranks files by score, which is commits × complexity, and lists change coupling (files that change together).
- `--top` caps the hotspot list and the coupling list.
- After the first run, run it again with `--exclude GLOB` for vendored, generated or archived paths, and for paths that change in every commit by convention, for example a changelog folder. The flag is repeatable and matches the repo path with fnmatch. A pattern that ends in `/` excludes that directory at the repo root. Use a glob such as `*/vendor/*` for a nested directory. Name each excluded pattern in the report.
- LOC and complexity come from the working tree, so uncommitted changes skew them. Run on a clean tree (`git status --porcelain` prints nothing), else say in the report that the tree was dirty.
- The coupling defaults (`--max-files 30`, `--min-shared 3`) are guesses. Say so in the report. Change them with those flags when the repo needs it.
- Add `--format json` when you want to parse the output.
- Exit 2 means the path is not a git work tree. Ask the user for the repo path.
- Shallow clone (`git rev-parse --is-shallow-repository` prints `true`), or fewer than about 20 commits in the window → say in the report that the signal is weak.

Check: you have the top 15 hotspots with their numbers, the coupling pairs, and the header line (window, commits analyzed, bulk commits skipped).

## Step 2. Explore the domain with parallel subagents

Spawn one read-only subagent per angle in `references/subagent-briefs.md`: structure, domain and data, workflows, health. Spawn all of them in one message.

- Build each brief from that file. Paste the hotspot top 15 from Step 1 into each brief.
- Add "Do not edit files." to every brief.
- Pin no model. In Claude Code, use the `Explore` agent type.
- Each finding needs a `file:line`. A finding without one is labelled "guess".

Wait for every subagent to return before you start Step 3.

Check: every subagent returned, and each finding has a `file:line` or the label "guess".

## Step 3. Find pain from fixes, reverts and review comments

Run:

```bash
python3 "<this skill's base directory>/scripts/git_signals.py" pain --repo "<target repo>" --since "12 months ago" --top 15
```

- Add the same `--exclude` flags as in Step 1.
- The script prints a commits table (sha, kind, subject, files), newest first, capped by `--top`. Read the subject and the diff (`git show <sha>`) of each commit in that table.
- The script matches words in the subject, so a match can be false. Read each subject and drop a false positive before you count it, for example "fix the docs wording" in a commit that fixes no defect.
- Name the procedure that the fixes repeat, for example a missed migration step or a forgotten config key.
- Read the review comments. Find the remote with `git remote -v`. Several remotes → use the remote the user names, else `origin`. Then check the CLI with `gh auth status` or `glab auth status`.
  - Pass `-R <owner>/<repo>` of that remote to every `gh` and `glab` command, because `gh` can default to the upstream in a fork clone. For `gh api`, write the owner and repo in the path.
  - GitHub remote and working `gh`: list the merged PRs of the last 12 months, with a cap of 100 PRs.

    ```bash
    gh pr list -R <owner>/<repo> --state merged --search "merged:>=<YYYY-MM-DD>" --limit 100 --json number,title,mergedAt
    gh pr view <number> -R <owner>/<repo> --json reviews,comments
    gh api "repos/<owner>/<repo>/pulls/<number>/comments" --paginate --jq '.[].body'
    ```

  - GitLab remote and working `glab`: read the MR notes, with the same window and cap. The list command does not filter by date. Read the merge date of each MR, and skip each MR merged before the window start `<YYYY-MM-DD>`.

    ```bash
    glab mr list -R <owner>/<repo> --merged --per-page 100
    glab mr view <iid> -R <owner>/<repo> --comments
    ```

  - At the 100-PR or 100-MR cap, read the comments in a subagent that returns a summary only. Strip bot markup such as HTML comments and badges. Stop early when the API rate limit is near (`gh api rate_limit` shows it), and say so in the report.
  - Neither works: use the commits only. Say in the report that review comments were not read, and why.
- A procedure counts as pain only when it repeats in more than one commit, PR or MR. Cite each one.

Check: you have a list of repeated procedures, each with its shas, PR numbers or MR numbers.

## Step 4. Sort each finding into one bucket

Put each finding from Steps 0 to 3 into exactly one bucket. Use the bucket rules and the one-line tests in `references/report-format.md`.

A defect found on the way (a broken path, a stale line, a bug) is not a finding. List it under "Defects seen" in the report, with its `file:line`.

Check: no finding is in more than one bucket, and no finding is without a bucket.

## Step 5. Write each skill candidate

For each finding in the skill bucket, fill the candidate template in `references/report-format.md`: name, trigger description, evidence, scripts it needs, 5 should-trigger prompts, 5 near-miss prompts, and the value score.

Check: each candidate has evidence (a hotspot or a `file:line`) and shows every factor of its value score with its basis.

## Step 6. Report the ranked plan

Write the report in chat with the layout in `references/report-format.md`.

- Rank the skill candidates by value score. Show the top 3 to 5 only.
- Fewer than 3 real candidates → report fewer. Never pad the list.
- Add a short list of the non-skill findings by bucket: CLAUDE.md or rules, hook, nothing.
- Name each signal that was weak or missing.

Check: every claim has a source or the label "guess", and the report invents no convention.

## Cost

A run costs one subagent per angle in Step 2, plus the git, `gh` or `glab` calls.
