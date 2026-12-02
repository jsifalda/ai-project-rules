# Report format

## Buckets

Put each finding into exactly one bucket.

| bucket | holds | one-line test |
|---|---|---|
| CLAUDE.md or .claude/rules/<path> | a fact or convention that is always needed | Does an agent need it in every session, or in every session that touches `<path>`? |
| hook | a rule that must be enforced | Does a miss cause damage, and can a command check it with no judgment? |
| skill | a procedure or reference that is needed sometimes | Is it a procedure or a long reference that only some tasks need? |
| nothing | Claude already knows it | Does a capable agent get it right from the code and general knowledge alone? |

- A finding that the existing agent instructions from Step 0 already encode goes to "nothing" with the note "already covered" and the source `file:line`. A hook that exists already counts too.
- Use `.claude/rules/<path>` instead of `CLAUDE.md` when the finding applies only to files under one path.
- Two tests pass → pick the bucket whose test the finding passes most clearly, and name the other bucket in its line.

## Skill candidate template

```markdown
### <rank>. <kebab-case-name>  (value <score>/25)

- Trigger description: "<what it does>. Use when <positive triggers>. Do NOT use for <negative triggers>."
- Evidence: <hotspot path with its score, coupling pair, fix or revert shas, PR or MR numbers, or file:line>
- Scripts it needs: <script and what it does, or "none">
- Should trigger:
  1. <prompt>
  2. <prompt>
  3. <prompt>
  4. <prompt>
  5. <prompt>
- Near miss (must not trigger):
  1. <prompt>
  2. <prompt>
  3. <prompt>
  4. <prompt>
  5. <prompt>
- Value: frequency <1-5> × cost of error <1-5> × gap <0, 0.25, 0.5, 0.75 or 1> = <score>
  - Frequency: <count of distinct commits, PRs or MRs in the window that needed the procedure, and the basis>
  - Cost of error: <one-line basis>
  - Gap: <one-line basis>
```

- Write each near-miss prompt close to the skill's domain, so that it tests the negative triggers.
- Write the trigger description to pass the frontmatter rules of the agent that will load it.

## Value score

The score is this skill's own ranking tool. It is not a convention of the target repo. Do not report it as one.

`score = frequency × cost of error × gap`, range 0 to 25. Show every factor with its one-line basis.

| factor | range | 1 or 0 | middle | 5 or 1 |
|---|---|---|---|---|
| frequency | 1 to 5 | 1: a few times a year | 3: about monthly | 5: weekly or more |
| cost of error | 1 to 5 | 1: a test or a lint gate catches it | 3: a failed build or an extra review round | 5: a revert, a production incident or data loss |
| gap | 0 to 1, in steps of 0.25 | 0: a capable agent does it right with no help | 0.5: it gets part of it right | 1: it cannot know it without the repo-specific procedure |

- Base frequency on the count of distinct commits, PRs or MRs in the window that needed the procedure. Name that count in the basis line. No count → label the basis "guess".
- The anchors in the table are guidance. Pick the nearest value and state the basis.

## Report layout

Write the report in chat in this order. Drop a section only when it is empty, and say that it is empty.

1. **Signals.** The window as absolute dates (the start date and today's date, not the script's relative "since" text), commits analyzed, bulk commits skipped, each `--exclude` pattern and why, a dirty working tree if there was one, the coupling flags (say that the defaults are guesses), and the review comment source (`gh`, `glab` or "commits only" with the reason). Say that hotspots and coupling count only files in the git index that are readable text in the working tree, so deleted and binary files are not in them. Pain lists files by their current name, and also lists files that no longer exist. Say when a signal is weak: a shallow clone, or fewer than about 20 commits in the window.
2. **Hotspots.** The top 15 table: path, commits, churn, LOC, complexity, score.
3. **Change coupling.** The top pairs: file a, file b, shared commits, degree %.
4. **Pain.** Each repeated procedure with its shas, PR numbers or MR numbers.
5. **Ranked plan.** The skill candidates from SKILL.md Step 6, one template each.
6. **Other findings by bucket.** One line each, with the source: CLAUDE.md or rules, hook, nothing (with "already covered" where it applies).
7. **Guesses and gaps.** Every claim labelled "guess", and each source that did not run. End with a "Defects seen" line: each defect found on the way (a broken path, a stale line, a bug), with its `file:line`.
