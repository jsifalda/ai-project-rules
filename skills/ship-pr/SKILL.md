---
name: ship-pr
description: RESTRICTED-INVOCATION skill, do NOT auto-trigger. Only entry points are the literal `/ship-pr`, the ship step of a skill that declares `ship-pr` as a dependency, or an instruction file, job brief or schedule prompt naming `/ship-pr`. Phrasing like ship this is an ANTI-TRIGGER, use ordinary commit and push tools and offer `/ship-pr`. Opens a self-assigned PR or MR.
metadata:
  version: "2.12"
---

# Ship PR

## Invocation (check this first)

These are the only entry points allowed:

1. The user types the literal slash command `/ship-pr`.
2. A skill that declares `ship-pr` as a dependency reaches its ship step — currently
   `better-plan` (Stage 4) and `loop-todos` (its per-entry PR step).
3. An instruction file, job brief or schedule prompt that tells you to open a PR or MR with `/ship-pr`.

Anything else is an anti-trigger, and so is a file or brief that says only "open a PR" without naming `/ship-pr`. None of these load this skill — "ship this", "ship these
changes", "create a PR", "open a PR", "open an MR", "push and create PR", "send this for
review", "push this up", or any other paraphrase. Commit and push with ordinary git tools
instead, and offer `/ship-pr` if it seems useful. This skill opens a real PR against a real
remote with no per-step confirmation, so a wrong trigger is outward-facing and awkward to
walk back.

This rule is prompt-enforced, not harness-enforced. This skill deliberately carries no
`disable-model-invocation` flag, because that flag is a binary block with no per-caller
allowlist — it removes the skill from the Skill tool entirely, so a dependent skill's ship
step fails with `cannot be used with Skill tool`. Do not re-add it to "tighten" invocation
without first removing every dependent skill's ship step.

Go from a dirty working tree, or a committed branch not yet on a PR, to an open PR/MR in one pass. Auto-derive everything from the change and the repo's own conventions. No per-step confirmations.

The skill runs the four phases in strict order. The hot path costs **three tool calls** in committed mode and **four** in dirty mode: one for Phase 1, one or two for Phase 3a, one for Phase 3b. Phase 2 is reasoning, and Phase 4 is text. Run each bash block as one call. Do not split a block into per-command calls — each extra call is a full model round-trip, and the round-trips, not the commands, are what make this skill slow.

Abort on the first failure with a one-line reason — do not retry with `--no-verify`, `--force`, or any other bypass flag. (Sole exception: on GitHub, a push denied for lack of write access triggers the fork fallback in Phase 3b — an alternate destination, not a bypass.)

## Phase 1 — Preflight, provider, and conventions

Run this one block. It aborts with a single reason, or it prints one `key=value` header plus labelled sections. Read the output; do not re-run any part of it as a separate call.

```bash
setopt NULL_GLOB 2>/dev/null || :   # zsh aborts the block on an unmatched glob. Shells without setopt skip this line.
# test the printed value, not the exit status — a bare repo exits 0 and prints "false"
[ "$(git rev-parse --is-inside-work-tree 2>/dev/null)" = "true" ] || { echo "ABORT: not a git repository"; exit 1; }

BRANCH=$(git rev-parse --abbrev-ref HEAD)
[ "$BRANCH" != "HEAD" ] || { echo "ABORT: detached HEAD — checkout a branch first"; exit 1; }

# resolve state files via git-path — inside a linked worktree .git is a file, not a dir.
# Test the rebase-merge / rebase-apply DIRECTORIES, not REBASE_HEAD. A rebase paused at
# a `break` or `edit` step has no REBASE_HEAD (no commit is being applied), so a
# REBASE_HEAD-only check reports "clean" mid-rebase. Edit a file during that pause and
# the run would branch, commit and push on top of an unfinished rebase.
for PAIR in rebase-merge:rebase rebase-apply:rebase MERGE_HEAD:merge \
            CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert sequencer:sequencer; do
  if [ -e "$(git rev-parse --git-path "${PAIR%%:*}")" ]; then
    echo "ABORT: ${PAIR##*:} in progress — finish or abort it first"; exit 1
  fi
done

# -uall expands an untracked directory into its individual files. Without it a new
# directory collapses to a single `?? dir/` line — the secret filter never sees the
# files inside, and staging that one path would add the whole tree recursively.
# core.quotePath=false stops git C-escaping non-ASCII names (café.md, not "caf\303\251.md").
# A name containing a space or a quote is STILL wrapped in double quotes — see Phase 3a.
PORCELAIN=$(git -c core.quotePath=false status --porcelain -uall) \
  || { echo "ABORT: git status failed"; exit 1; }
# A clean tree on the default branch has nothing to ship. Abort here, before any
# remote or provider check, so the no-op path stays network-free.
if [ -z "$PORCELAIN" ]; then
  LOCAL_DEFAULT=$(git symbolic-ref refs/remotes/origin/HEAD --short 2>/dev/null | sed 's|^origin/||')
  [ -n "$LOCAL_DEFAULT" ] && [ "$BRANCH" = "$LOCAL_DEFAULT" ] && { echo "ABORT: no changes to commit"; exit 1; }
fi

ORIGIN_URL=$(git remote get-url origin 2>/dev/null) || { echo "ABORT: no origin remote configured"; exit 1; }

# Reduce a remote URL to host + path, so the two transports for one repo compare equal:
#   https://github.com/acme/widget.git  ->  github.com/acme/widget
#   git@github.com:acme/widget.git      ->  github.com/acme/widget
#   ssh://git@ssh.github.com:443/acme/widget.git  ->  ssh.github.com/acme/widget
# Strip a port from the scheme form only. In the scp form `git@host:12345/r`, 12345 is an owner.
# Braces are required: Claude Code replaces a bare $<digit> in a SKILL.md with a skill argument.
norm_remote() {
  printf '%s' "${1}" | sed -E 's#^([a-zA-Z0-9+.-]+://)([^/@]*@)?([^/:]+):[0-9]+/#\1\2\3/#; s#^[a-zA-Z0-9+.-]+://##; s#^[^/@]*@##; s#:#/#; s#/+$##; s#\.git$##'
}

# A scheme-form URL can hold `user:token@`. Strip it before an abort message prints the URL.
# The scp form `git@host:o/r` holds no secret.
redact_url() {
  printf '%s' "${1}" | sed -E 's#^([a-zA-Z0-9+.-]+://)[^/]*@#\1#'
}

# `get-url` returns the FETCH url. If a repo really pushes to a DIFFERENT repo, the branch
# lands on one and the PR opens on the other. Compare host+path, not the raw strings —
# "fetch over HTTPS, push over SSH, same repo" is a normal setup and must not abort.
PUSH_URL=$(git remote get-url --push origin 2>/dev/null) || PUSH_URL="$ORIGIN_URL"
if [ "$(norm_remote "$PUSH_URL")" != "$(norm_remote "$ORIGIN_URL")" ]; then
  echo "ABORT: origin fetch and push point at different repos — push goes to $(redact_url "$PUSH_URL")"; exit 1
fi
HOST=$(printf '%s' "$ORIGIN_URL" | sed -E 's#^[a-zA-Z0-9+.-]+://##; s#^[^/@]*@##; s#[:/].*$##')
# Host/owner/repo of origin, parsed from the URL text alone, so this stays network-free.
# https://github.com/o/r.git, git@github.com:o/r.git and ssh://git@github.com/o/r all give github.com/o/r.
# gh --repo takes HOST/OWNER/REPO, so a GitHub Enterprise remote keeps its host.
# Every gh call in the main GitHub block of Phase 3b names this slug (or a PR URL). In a fork clone made with
# `gh repo clone`, gh's default repo is the upstream, and a bare `gh pr create` opens
# the PR there.
ORIGIN_SLUG=$(norm_remote "$ORIGIN_URL")
case "$ORIGIN_SLUG" in
  *//*) echo "ABORT: cannot read host/owner/repo from origin URL: $(redact_url "$ORIGIN_URL")"; exit 1 ;;
  */*/*) ;;
  *) echo "ABORT: cannot read host/owner/repo from origin URL: $(redact_url "$ORIGIN_URL")"; exit 1 ;;
esac
case "$HOST" in
  github.com|*.github.*) PROVIDER=gh ;;
  gitlab.com|*gitlab*)   PROVIDER=glab ;;
  *) echo "ABORT: unsupported remote host: $HOST"; exit 1 ;;
esac
# GitLab allows subgroups (host/g/sub/r). GitHub allows only host/owner/repo.
if [ "$PROVIDER" = gh ]; then
  case "$ORIGIN_SLUG" in
    */*/*/*) echo "ABORT: cannot read host/owner/repo from origin URL: $(redact_url "$ORIGIN_URL")"; exit 1 ;;
  esac
fi

# presence only — a shell builtin, ~0ms, no network
command -v "$PROVIDER" >/dev/null 2>&1 || { echo "ABORT: $PROVIDER not installed"; exit 1; }

DEFAULT_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD --short 2>/dev/null | sed 's|^origin/||')
if [ -z "$DEFAULT_BRANCH" ]; then   # network fallback only when the local ref is unset
  if [ "$PROVIDER" = gh ]; then
    DEFAULT_BRANCH=$(gh repo view "$ORIGIN_SLUG" --json defaultBranchRef -q .defaultBranchRef.name 2>/dev/null)
  else
    DEFAULT_BRANCH=$(glab repo view -F json 2>/dev/null | jq -r '.default_branch // empty')
  fi
fi

# Two entry states. A dirty tree ships its working-tree changes. A clean tree ships only when the
# branch already carries commits the default branch lacks — a repo whose rules require
# a commit before the ship (a bundled changelog commit, a TDD cycle) lands here.
if [ -n "$PORCELAIN" ]; then
  MODE=dirty; AHEAD=0
else
  # Committed mode cannot proceed on guesses: it needs the default branch name AND its
  # local remote-tracking ref, or the ahead count is meaningless. Each gap gets its own
  # message — "no changes to commit" is reserved for a branch that truly carries nothing.
  [ -n "$DEFAULT_BRANCH" ] || { echo "ABORT: default branch unknown — ask the user, then re-run"; exit 1; }
  [ "$BRANCH" != "$DEFAULT_BRANCH" ] || { echo "ABORT: no changes to commit"; exit 1; }
  git rev-parse --verify -q "refs/remotes/origin/$DEFAULT_BRANCH" >/dev/null \
    || { echo "ABORT: no local ref for origin/$DEFAULT_BRANCH — run: git fetch origin $DEFAULT_BRANCH"; exit 1; }
  AHEAD=$(git rev-list --count "origin/$DEFAULT_BRANCH..HEAD")
  [ "$AHEAD" -gt 0 ] || { echo "ABORT: no changes to commit"; exit 1; }
  MODE=committed
fi

echo "branch=$BRANCH"
echo "mode=$MODE"
echo "ahead=$AHEAD"
echo "provider=$PROVIDER"
echo "host=$HOST"
echo "default_branch=$DEFAULT_BRANCH"
echo "origin_slug=$ORIGIN_SLUG"
echo "user_name=$(git config user.name)"

echo "--- status ---";   printf '%s\n' "$PORCELAIN"
echo "--- log ---";      git log --pretty=%s -20

if [ "$MODE" = committed ]; then
  echo "--- commits ---"; git log --reverse --format='== %h %s%n%b' "origin/$DEFAULT_BRANCH..HEAD"
fi

echo "--- branches ---"; git branch -a --sort=-committerdate | head -12

# one grep pass over every convention file — never one read per file.
# Deduplicate by content first: AGENTS.md is usually a symlink to CLAUDE.md,
# and a grep over both prints every rule twice.
echo "--- conventions ---"
set --
SEEN=""
for F in AGENTS.md CLAUDE.md .claude/CLAUDE.md CONTRIBUTING.md \
         .github/PULL_REQUEST_TEMPLATE.md .github/pull_request_template.md \
         .gitlab/merge_request_templates/*; do
  [ -f "$F" ] || continue
  K=$(cksum < "$F" | tr ' ' '-')   # keep the CRC/size separator — "12 345" must not equal "123 45"
  case " $SEEN " in *" $K "*) continue ;; esac
  SEEN="$SEEN $K"
  set -- "$@" "$F"
done
[ "$#" -gt 0 ] && grep -HinE 'branch|commit|conventional|pull request|merge request|ticket|prefix|sign-?off' "$@" 2>/dev/null | head -40   # -H keeps the filename even for a single file

echo "--- pr template ---"
for T in .github/PULL_REQUEST_TEMPLATE.md .github/pull_request_template.md .gitlab/merge_request_templates/*; do
  if [ -f "$T" ]; then
    echo "== $T"; head -c 4000 "$T"; echo
    [ "$(wc -c < "$T")" -gt 4000 ] && echo "== (truncated at 4000 bytes)"
    break
  fi
done

# Top level only: shipped/ holds images an earlier ship embedded, stale/ holds images set aside
# as not part of this change. No image prints no section.
SHOT_DIR=$(git rev-parse --git-path ui-screenshots)
case "$SHOT_DIR" in /*) ;; *) SHOT_DIR="$PWD/$SHOT_DIR" ;; esac
SHOT_HDR=""
for F in "$SHOT_DIR"/*; do
  [ -f "$F" ] || continue
  case "${F##*/}" in
    *.[pP][nN][gG]|*.[jJ][pP][gG]|*.[jJ][pP][eE][gG]|*.[gG][iI][fF]|*.[wW][eE][bB][pP])
      [ -n "$SHOT_HDR" ] || { echo "--- screenshots ---"; SHOT_HDR=1; }
      printf '%s\n' "$F" ;;
  esac
done

exit 0   # every real abort above exited 1 already — never leak a stray status
```

Read the result like this:

- Any `ABORT:` line ends the run. Print that reason and stop.
- `default_branch=` empty — ask the user once for the default branch, then continue.
- `default_branch=` is read from the local `refs/remotes/origin/HEAD`, which is set at clone time and never refreshed here. A refresh is a network call on every run, which is the cost this skill exists to avoid. If the remote renamed its default branch, that local ref goes stale and the PR targets the wrong base. The symptom is loud — `gh pr create` rejects a base that no longer exists — and `git remote set-head origin -a` repairs it. Run that once if you see it.
- `origin_slug=` is the `host/owner/repo` of `origin`. Pass it to Phase 3b as `ORIGIN_SLUG`.
- `mode=committed` means the branch is already committed and Phase 3a only pushes. `--- commits ---` lists the commits the PR will carry, oldest first, and it is the source for the title and body in Phase 2.
- `--- status ---` is the file inventory for Phase 2 and Phase 3a. Do not fetch it again.
- `--- conventions ---` and `--- pr template ---` carry the repo's own rules. These files often
  state explicit branch, commit, and PR rules. Honor them when present — they beat every default below.
- If a PR/MR template printed, the template **is** the body. Fill it in instead of the default `## Summary`, then add `## Verification` below its last section.
- `--- screenshots ---` lists, by absolute path, the UI screenshots a verification rule saved for this change in `$(git rev-parse --git-path ui-screenshots)/`. It prints only when that directory holds a png, jpg, jpeg, gif or webp file at its top level. The `shipped/` and `stale/` subfolders are ignored. When it printed, Phase 3b uploads those images and appends a `## Screenshots` section to the body of a new PR/MR (the fork fallback and an already-open PR/MR skip it with a `WARN:` line), and Phase 4 reports how many it embedded. When it did not print, Phase 3b and Phase 4 skip every screenshot step: no `screenshots=` line and no report line.

Infer style from the log and branch sections. Look for these patterns:

- Conventional commits: `feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `test:`, `perf:`, with optional `(scope)`
- Branch prefixes: `feature/`, `fix/`, `feat/`, `chore/`, `<username>/`, or `<TICKET-ID>-`
- Ticket-ID embedding: `[ABC-123]`, `(ABC-123)`, or `ABC-123` in the subject

If signals conflict or are absent, fall back to:

- Commit: conventional commits (`type: subject` or `type(scope): subject`)
- Branch: `<type>/<kebab-slug>`

Do **not** look up the upstream repo slug here. The fork fallback in Phase 3b is the only consumer, that path is almost never taken, and the lookup is a network call. Phase 3b gets it lazily. Phase 1 `origin_slug=` is the `host/owner/repo` of `origin`, parsed from the remote URL with no network call. The main GitHub block in Phase 3b passes it to every `gh` call. The fork fallback sets its own value.

## Phase 2 — Derive branch name, commit message, PR title and body

First answer one question:

```
Who authored the working-tree changes?
  mode=committed           -> the commits are the message. Read
                              no diff, except the one --stat call
                              the ## Verification rules name. A PR
                              template from Phase 1 still shapes
                              the body.

  I did, in this session   -> write the message from what you did.
                              NO diff read at all. The Phase 1 porcelain
                              output is the file inventory.

  Subagents I dispatched   -> git diff HEAD --stat
                              Reconcile it against the task summaries you
                              hold. Read the full git diff HEAD ONLY for a
                              file the summaries did not lead you to expect.

  Someone else / earlier   -> git diff HEAD --stat
  session                     then git diff HEAD if the stat leaves the
                              commit type ambiguous
```

In committed mode the commits already carry the message, so derive the PR from them and write no
new one. A single commit — the PR title is its subject and the `## Summary` bullets are its body
verbatim, the repo convention for a single-commit PR. Several commits — the title takes the
dominant type and scope, and 1-3 bullets cover them together. The branch name is the current
branch, never derived. `## Verification` never comes from the commits.

The reason: in most `/ship-pr` runs you just made the changes. You know the type, the scope, and the why better than any diff reader. To re-read the diff is to re-derive what is already in context, and it costs a large block of tokens.

The middle branch exists because a delegating run is different. When work was routed to subagents, you hold their task summaries, not their diffs. A subagent can touch a file its summary never mentions. `--stat` is one line per file and it costs almost nothing, so read it and check the file list against what you expect. Write the message from your own knowledge; use the stat to catch what the summaries left out.

This does not weaken the secret scan in Phase 3a. That scan tests path globs and file size only. It never reads diff content.

Decide:

- **Type** — feat / fix / refactor / docs / chore / test / perf, based on what the change actually does (new behavior vs. corrected behavior vs. internal cleanup vs. docs-only)
- **Scope** — optional, only if the change is clearly scoped to one module/area visible in the changed paths
- **Subject** — imperative, ≤72 chars, no trailing period
- **Branch name** — matches detected convention; topic portion ≤50 chars, kebab-case. Example: `feat/parse-multipart-upload`, `jsmith/fix-login-redirect`
- **Commit body** — read `## Commit body` in `rules/git-ship.md` at the root of the repo that holds this skill, and follow it. Cannot read it → write bullets of what was done, why, and `New dependency: <name>` for each one added. Skip the body for a typo or reformat. On a single-commit MR/PR the body becomes the description verbatim — keep it clean.
- **PR title** — same as the commit subject for single-commit PRs.
- **PR body** — a `## Summary` section, then a `## Verification` section:

  ```markdown
  ## Summary
  - <1–3 bullets covering what and why>

  ## Verification

  **Verified**
  - <command or action> → <observed result>

  **Not verified**
  - <behavior or gate> → <why>
  ```

  Add a `## Test plan` section ONLY if the user explicitly asks for one. Not by default.

  Rules for `## Verification`:

  - Write it in every PR/MR, both modes, with or without a repo template. Put it last, after every template section. Only the `## Screenshots` section goes below it.
  - Under `**Verified**`, list each step taken to check the change, one bullet per step: builds, tests, lint, reviews, end-to-end runs, manual and browser checks.
  - Give the real command or action and the result you observed. A step that failed and led to a fix gets a bullet with both.
  - List only a step whose result is in this session or in a subagent's report. Add `(subagent report)` to the second kind. Never infer a step from the diff, a CI file or a commit message.
  - Under `**Not verified**`, list each changed behavior or project gate with no passing check, and why: no access, unsafe to run, tool missing, not run.
  - You did not author the change → take the changed behaviors from the commit messages, `git diff --stat --merge-base "origin/<default-branch>"` and the untracked files (`??`) in `--- status ---`, and list each one with no result on record here.
  - Count as a gate each check the repo's instruction files or your own rules require for this change, a skipped code review included. Do not know them → read those files first.
  - A check that ran before the last edit to what it covers goes under `**Not verified**`, unless you run it again first.
  - No step on record → write `- None, no check ran in this session` under `**Verified**`.
  - Write `- None` under `**Not verified**` only when a check passed for every changed behavior and project gate.
  - A template already has a `## Verification` heading → move that section to the end and fill it. Never write the heading twice.
  - Fill a template's own testing section or checklist too, from the same facts. Never tick a box for a step that did not run.
  - Never write a secret, a home path, a host name or customer data in a step. Use a placeholder.
  - Never put this section in the commit body.

  Never write a `## Screenshots` section yourself. When Phase 1 printed `--- screenshots ---`, the Phase 3b block appends it as the last section, after `## Verification`, with only the images that uploaded. Write the rest of the body as usual. No screenshots → no section.

  The diff changes a rendered UI file (`tsx`, `jsx`, `vue`, `svelte`, `astro`, `css`, `scss`, `html`, not a test or a story file) and Phase 1 printed no `--- screenshots ---` → write one line `Screenshots: n/a (<reason>)` in the body, directly above `## Verification`. This line and the `## Screenshots` section never both appear.

  A tool saved an image elsewhere (for example a shared browser output folder) → copy it into `$(git rev-parse --git-path ui-screenshots)/` before Phase 1, so Phase 1 lists it.

  When Phase 1 printed `--- screenshots ---`, compare the list with the screenshots this session saved for this change (its `screenshots:` report line). Move each listed image that does not belong to this change into the `stale/` subfolder of that directory before Phase 3b (`command mkdir -p -- <dir>/stale && command mv -f -- <image> <dir>/stale/`). A run with no such knowledge (a fresh session) keeps the list as is.
- **Assignee** — the new PR/MR is self-assigned to the authenticated CLI user (you). On both providers this is a dedicated post-create step; the result is read back and reported, never fired blind. Best-effort, never blocks the ship, never fails silently — see Phase 3b.

## Phase 3 — Execute

3a branches, stages, commits and pushes, as one bash block in committed mode and two in dirty mode (stage, then commit and push); 3b opens the PR/MR and reads the assignee back. Stop on the first failure — do NOT retry with `--no-verify`, `--no-gpg-sign`, `--force`, or `--amend`. The sole exception is a push denied for lack of write access on GitHub, which triggers the fork fallback in 3b (an alternate destination, not a bypass).

### 3a. Branch, stage, commit, push

#### Committed mode (mode=committed)

The branch already carries its commits, so this phase is one push and nothing else.

```bash
set -e
DEFAULT_BRANCH="<default-branch>"
[ -n "$DEFAULT_BRANCH" ] || { echo "ABORT: default branch unknown — ask the user, then re-run"; exit 1; }
CAND=$(git rev-parse --abbrev-ref HEAD)
[ "$CAND" != "$DEFAULT_BRANCH" ] || { echo "ABORT: refusing to push the default branch"; exit 1; }

# The dirty-mode filter guards what that mode stages. Here the commits already exist, so
# scan the paths they add or change against the same patterns before anything leaves the
# machine. Per commit, not one tree diff: a secret committed and removed two commits later
# is absent from the end-to-end diff but its blob still ships with the push.
# Enumerate first and fail closed: a scan that cannot list the range must not fall through
# to the push. The loop reads a variable, not a pipe, so `exit 1` ends the script.
set -o pipefail
SCAN=$(git log --name-only --diff-filter=AMR --format= "origin/$DEFAULT_BRANCH..HEAD" | sort -u) \
  || { echo "ABORT: cannot list the commits to push"; exit 1; }
while IFS= read -r P; do
  [ -n "$P" ] || continue
  case "$P" in
    .env.example|.env.sample|*/.env.example|*/.env.sample) ;;
    .env*|*/.env*|*.pem|*.key|*.p12|*.pfx|id_rsa*|*/id_rsa*|id_ed25519*|*/id_ed25519*|id_ecdsa*|*/id_ecdsa*|credentials*|*/credentials*|*credentials.json|*service-account*.json)
      echo "ABORT: committed file looks like a secret: $P — confirm to proceed"; exit 1 ;;
  esac
  # A path removed later in the range has no blob at HEAD; it met the name scan above.
  if git cat-file -e "HEAD:$P" 2>/dev/null && [ "$(git cat-file -s "HEAD:$P")" -gt 10485760 ]; then
    echo "ABORT: committed file larger than 10 MB: $P"; exit 1
  fi
done <<< "$SCAN"

echo "branch=$CAND"
echo "commit=$(git rev-parse --short HEAD)"
# Phase 3b posts no comment for a push with nothing new. Ask the remote before the push:
# a tracking ref can be stale, and a single-branch clone has none for this branch.
if [ "$(git ls-remote origin "refs/heads/$CAND" | cut -f1)" = "$(git rev-parse HEAD)" ]; then echo "pushed=no"; else echo "pushed=yes"; fi
git push -u origin "$CAND"
```

No staging and no commit. The scan covers every path any commit in the range adds or changes, with the same patterns and size cap dirty mode applies to staged paths. The size check reads the blob at `HEAD`, so a path removed later in the range passes the size check but still meets the name patterns. A hit aborts before the push, and the user decides, exactly as in dirty mode. Never `--force`. A non-fast-forward rejection aborts with git's own error, and a push denied for lack of write access takes the GitHub fork fallback in 3b, both as in dirty mode.

#### Dirty mode (mode=dirty)

Everything from here to the end of 3a runs in dirty mode only.

Before you write the block, filter the Phase 1 porcelain list yourself. That list comes from `git status --porcelain -uall`, which expands an untracked directory into its individual files. One exception: a submodule whose pointer moved appears as a bare directory (` M vendor/lib`). `-uall` does not expand submodules, and it does not need to — `git add` stages one gitlink for it, not a tree. Drop every path that matches a secret pattern:

- `.env*` except `.env.example` and `.env.sample`
- `*.pem`, `*.key`, `*.p12`, `*.pfx`
- `id_rsa*`, `id_ed25519*`, `id_ecdsa*`
- `credentials*`, `*credentials.json`, `*service-account*.json`
- Files larger than 10 MB

If a suspicious file is the only change, abort and ask the user explicitly.

Then put the surviving paths, one per line, into the `PATHS` heredoc below. Carry the literal list for two reasons. It keeps staging explicit-path, so the never-`git add -A` rule holds inside a single call. And it avoids parsing `--porcelain -z` in shell, which is fragile for renames (`R  old -> new` is two paths in one record).

Write each path as the **bare path**, not the porcelain line. Three rules:

1. **Drop the first 3 characters.** A porcelain line is 2 status characters plus a space, then the path. `git add -- " M src/app.ts"` fails; `git add -- "src/app.ts"` works.
2. **Unwrap a quoted path.** Phase 1 sets `core.quotePath=false`, so a non-ASCII name arrives bare. A name holding a space, a quote, or a control character is still wrapped in double quotes with backslash escapes — `"two words.md"`. Strip the quotes and unescape before writing the line. Verified: `git add -- '"two words.md"'` fails with `pathspec … did not match any files`, and under `set -e` that kills the block after the checkout.
3. **A rename is two paths.** `R  old -> new` needs both `old` and `new` on their own lines.

```bash
set -e

DEFAULT_BRANCH="<default-branch>"
WANTED="<derived-branch>"

# Both must be non-empty. An empty DEFAULT_BRANCH makes the test below always false,
# so the run would stay on the default branch and push a commit straight to it.
[ -n "$DEFAULT_BRANCH" ] || { echo "ABORT: default branch unknown — ask the user, then re-run"; exit 1; }
[ -n "$WANTED" ] || { echo "ABORT: no branch name derived"; exit 1; }

CURRENT=$(git rev-parse --abbrev-ref HEAD)
if [ "$CURRENT" = "$DEFAULT_BRANCH" ]; then
  CAND="$WANTED"; N=2
  while git show-ref --verify --quiet "refs/heads/$CAND" \
     || git ls-remote --exit-code --heads origin "$CAND" >/dev/null 2>&1; do
    CAND="$WANTED-$N"; N=$((N+1))
  done
  git checkout -b "$CAND"
  echo "started_on_default=yes"   # this run cut the PR branch from the default branch
else
  CAND="$CURRENT"   # already on a feature branch — append to it
  echo "started_on_default=no"
fi
echo "branch=$CAND"   # echo BEFORE anything that can fail — see the note below

# Never commit to the default branch. The test above is the only thing standing between
# this run and that hard rule, so assert the result rather than trusting it.
[ "$CAND" != "$DEFAULT_BRANCH" ] || { echo "ABORT: refusing to commit to the default branch"; exit 1; }

# Start from a clean index. An earlier aborted run can leave paths staged, and the commit
# below would sweep them in — including a path the secret filter dropped on this pass.
git reset -q

while IFS= read -r P; do
  [ -n "$P" ] || continue
  # An added-then-deleted path (porcelain `AD`) is gone after the reset above and there is
  # nothing left to commit for it. Skip it rather than letting `git add` fail the block.
  if [ ! -e "$P" ] && ! git cat-file -e "HEAD:$P" 2>/dev/null; then
    echo "skip=$P (added then deleted — nothing to commit)"; continue
  fi
  # An UNtracked directory would stage its whole tree recursively and skip both guards
  # below. A TRACKED directory is a submodule gitlink — `git add` stages one pointer, not
  # a tree, so it is safe and must be allowed or no submodule repo could ever ship.
  # -L first: a symlink TO a directory is safe too; `git add` stages the link.
  case "$P" in */) echo "ABORT: untracked directory, not a file: $P"; exit 1 ;; esac
  if [ -d "$P" ] && [ ! -L "$P" ] && ! git ls-files --error-unmatch -- "$P" >/dev/null 2>&1; then
    echo "ABORT: untracked directory, not a file: $P"; exit 1
  fi
  if [ -f "$P" ] && [ -n "$(find "$P" -size +10M)" ]; then
    echo "ABORT: file larger than 10 MB: $P"; exit 1
  fi
  git add -- "$P"
done <<'PATHS'
<one path per line, secret-filtered>
PATHS
```

Run the second block only when the first exits 0.

```bash
set -e
DEFAULT_BRANCH="<default-branch>"
CAND=$(git rev-parse --abbrev-ref HEAD)   # read, never pasted: a branch name can hold $(...)
[ -n "$DEFAULT_BRANCH" ] || { echo "ABORT: default branch unknown — ask the user, then re-run"; exit 1; }
[ "$CAND" != "$DEFAULT_BRANCH" ] || { echo "ABORT: refusing to commit to the default branch"; exit 1; }

git commit -m "$(cat <<'MSG'
<subject>

<body per the Commit body rule above, omitted when it skips the body>
MSG
)"
echo "commit=$(git rev-parse --short HEAD)"   # echo BEFORE the push, for the same reason

git push -u origin "$CAND"
```

Rules for these blocks:

- `set -e` stops each block on its first failure. The second block runs only after the first exits 0, so a failed staging guard never reaches the commit, and a failed hook stops before the push.
- Never put two heredocs in one Bash call. Claude Code 2.1.309+ misreads a heredoc on the line right after another heredoc's terminator and asks for approval, which an unattended run auto-denies. That is why staging and commit are separate blocks.
- Never redirect stderr in these blocks. A pre-commit hook's error must reach the user verbatim.
- No `--no-verify`. If a pre-commit hook fails, fix the underlying issue (or surface it to the user) — do not bypass.
- If the commit fails, do not run `--amend` to "retry". Create a NEW commit after fixing.
- Never `--force` or `--force-with-lease` on the push.
- Echo `branch=` and `commit=` **before** the step that can fail, never after. `set -e` stops the block on a failed push, and a push denied for lack of write access is exactly what starts the fork fallback. That fallback needs the real branch name — which may carry a `-2` / `-3` suffix — so the name must already be on stdout when the push dies.
- Never hand an **untracked** directory to the staging loop. `git add -- "dir/"` stages the whole tree recursively, and neither the secret filter nor the size guard can see the files inside. Phase 1 uses `git status --porcelain -uall`, so untracked files are listed individually and this case should not arise; the guard in the loop is the backstop. A **tracked** directory is a different thing — it is a submodule gitlink, `git add` stages a single pointer for it, and the guard lets it through.
- A branch created but left commitless leaves nothing on the remote — it was never pushed. It is not inert locally, though. An abort partway through the staging loop leaves the new branch checked out and the already-added paths sitting in the index. That is why the block runs `git reset -q` before it stages: on a re-run `CURRENT` is no longer the default branch, so the `else` path is taken, and without the reset the commit would sweep in leftovers from the previous attempt — including a path the secret filter dropped this time.

### 3b. Open the PR/MR and read the assignee back — one block

Run the block for the detected provider. Each one echoes the values Phase 4 reports, so Phase 4 makes no further calls.

**Return to the default branch.** Each block ends by checking out the default branch again when this run cut the PR branch from it, so a long-lived checkout never stays parked on an unmerged PR branch. Set `STARTED_ON_DEFAULT` to the `started_on_default=` value the dirty-mode staging block in Phase 3a printed. That block tests the live branch against the default branch it was given, so a default branch the user supplied counts too. Committed mode prints no such line and is always `no`, because Phase 1 aborts on the default branch. A run that started on a feature branch stays there, because its caller works on that branch next (a stacked PR, a follow-up fix to an open PR). The switch is best-effort: when the default branch is checked out in another worktree it stays and says why, and a failed checkout prints a `WARN:` line. It never fails the ship, never fetches or pulls, and runs only after the PR/MR URL is known. Uncommitted files the secret filter left out carry over with the checkout.

**Verification.** Each block reads the whole body into `BODY` first, and aborts when it holds no `## Verification` section, an empty one, or one with an unfilled `- ...` bullet. An already-open PR/MR keeps its own body, so the block posts the section there as one comment, and only when `PUSHED=yes`. With `PUSHED=no` it prints a `WARN:` line instead. Set `PUSHED` to the `pushed=` value committed mode printed in Phase 3a. Dirty mode prints no such line and is always `yes`, because it always commits. The fork block works the value out itself. A failed comment prints a `WARN:` line and never fails the ship.

**Screenshots.** Each block also embeds the images Phase 1 listed under `--- screenshots ---`, inside the same call, before the create. Like self-assignment, this step is best-effort: any failure prints a `WARN: screenshots …` line with its error, and the PR/MR still opens, without the section or with only the images that uploaded. Never abort the ship over a screenshot.

- No image in the directory → the step does nothing and prints nothing. It makes no network call.
- Both blocks call `scripts/pr-screenshots.sh` of this skill. Take its path from the base directory your agent gave when it loaded this skill, as `log-papercut` does. The script owns the checks, the upload and the markdown. Any agent can call it alone: `pr-screenshots.sh [--public-ok] [--ok-file <path>] <image>...`, inside the repo, on the PR head branch, with images from any folder.
- The script prints only the `## Screenshots` block on stdout, or nothing when no image uploaded. It prints `WARN:` lines on stderr. It exits 0 when the run worked, even if it skipped images. `--ok-file` receives the path of each uploaded image, so the block can move them later.
- The script skips, with a `WARN:` line, a name with a character outside `A-Z a-z 0-9 . _ -` (a space, a tab, a newline), a symlink, a file that is not png, jpg, jpeg, gif or webp, a file over 10 MB, and a second file with the same name.
- The script refuses a public repo, or one whose visibility it cannot read, with exit 3 and a one-line reason on stderr. The PR/MR then opens without the section. Fill `SHOT_FLAGS` with `--public-ok` only when the user or a project rule says the images show fixture data and may be public. Each screenshot on a public repo is public and permanent.
- GitHub: the script writes the images as blobs, builds an orphan commit that holds only them (`git hash-object -w`, `git mktree`, `git commit-tree`), and pushes it to `refs/ui-screenshots/<branch>/<sha>` on `origin`. The index, the working tree and the PR branch never change. That ref is not a branch, and the sha in its name makes it new on every run, so the push never needs `--force`. Each link is `https://<host>/<owner>/<repo>/blob/<sha>/<file>?raw=true`. Screenshot refs stay on `origin` and the skill never deletes them.
- GitLab: the script uploads each image with `glab api --method POST projects/:id/uploads --form "file=@<path>"` and embeds the `markdown` field of the reply. `--form` sends a multipart upload. `-F` would send the file as a text field, which the endpoint rejects with HTTP 400. An older glab without `--form` fails that upload with a `WARN:` line.
- The section goes last in the body, after `## Verification`.
- An already-open PR/MR keeps its own body. When the directory holds an image, the block first looks for an open PR/MR for the branch (`gh pr list`, `glab mr list`). When it finds one, it uploads and pushes nothing and prints one `WARN:` line. A PR/MR that opens after that check, or one a glab without `mr list -F json` cannot list, gets the same `WARN:` line after the create. Its images are then already uploaded or pushed, but no body links them.
- After the URL is known, the block moves each embedded image to `ui-screenshots/shipped/<pr-or-mr-number>/`, so the next ship does not embed it again. Skipped and failed images stay in place.
- The block echoes `screenshots=<n embedded>` only when the directory held an image.

**GitHub:**

```bash
setopt NULL_GLOB 2>/dev/null || :   # zsh aborts the block on an unmatched glob, as in Phase 1
set -e
DEFAULT_BRANCH="<default-branch>"
ORIGIN_SLUG="<origin-slug>"   # from Phase 1 `origin_slug=`
BRANCH=$(git rev-parse --abbrev-ref HEAD)   # read, never pasted: a branch name can hold $(...)
SHOT_SH="<this skill's base directory>/scripts/pr-screenshots.sh"   # resolve it as log-papercut does
PUSHED="<yes|no>"   # the pushed= value 3a printed; yes in dirty mode
BODY=$(cat <<'BODY'
## Summary
- ...

## Verification

**Verified**
- ...

**Not verified**
- ...
BODY
)
# The last match wins, so an earlier copy of the heading cannot widen the section.
# The added newline lets the heading match on the first line too, as with an empty template.
VERIFICATION=$'\n'$BODY
VERIFICATION=${VERIFICATION##*$'\n## Verification\n'}
[ "$VERIFICATION" != $'\n'"$BODY" ] && [ -n "$(printf '%s' "$VERIFICATION" | tr -d '[:space:]')" ] && ! printf '%s\n' "$VERIFICATION" | grep -qxF -- '- ...' || { echo "ABORT: PR body has no filled ## Verification section — add it, then re-run this block"; exit 1; }

SHOT_DIR=$(git rev-parse --git-path ui-screenshots)
case "$SHOT_DIR" in /*) ;; *) SHOT_DIR="$PWD/$SHOT_DIR" ;; esac
SHOT_N=0; SHOT_IMG=(); SHOT_OK=(); SHOT_SECTION=""; OPEN_PR=""
for F in "$SHOT_DIR"/*; do
  [ -f "$F" ] || continue
  case "${F##*/}" in *.[pP][nN][gG]|*.[jJ][pP][gG]|*.[jJ][pP][eE][gG]|*.[gG][iI][fF]|*.[wW][eE][bB][pP]) SHOT_IMG+=("$F") ;; esac
done
SHOT_TOTAL=${#SHOT_IMG[@]}
# Checked before the push: an open PR keeps its own body, so a pushed ref would publish unused images.
if [ "$SHOT_TOTAL" -gt 0 ]; then
  OPEN_PR=$(gh pr list --repo "$ORIGIN_SLUG" --head "$BRANCH" --base "$DEFAULT_BRANCH" \
              --state open \
              --json url,isCrossRepository -q 'map(select(.isCrossRepository|not))[0].url' 2>/dev/null || true)
fi
if [ -n "$OPEN_PR" ]; then
  echo "WARN: screenshots not added — an open PR for this branch keeps its own body, nothing uploaded"; SHOT_IMG=()
fi
if [ "${#SHOT_IMG[@]}" -gt 0 ]; then
  SHOT_OKF=$(mktemp)
  SHOT_FLAGS=()   # add --public-ok only when the user or a project rule says the images show fixture data and may be public
  # The script prints the "## Screenshots" block on stdout and WARN lines on stderr. Exit 3 means a public repo.
  SHOT_MD=$(bash "$SHOT_SH" ${SHOT_FLAGS[@]+"${SHOT_FLAGS[@]}"} --ok-file "$SHOT_OKF" "${SHOT_IMG[@]}") || SHOT_MD=""
  if [ -n "$SHOT_MD" ]; then
    SHOT_SECTION=$(printf '\n\n%s' "$SHOT_MD")
    while IFS= read -r F; do SHOT_OK+=("$F"); done < "$SHOT_OKF"
    SHOT_N=${#SHOT_OK[@]}
  fi
  rm -f "$SHOT_OKF"
fi

# Every gh call below names the origin repo (--repo) or the PR (its URL). Never rely on
# gh's default repo: in a fork clone made with `gh repo clone` it is the upstream.
# Do NOT pass --assignee to the create. Assignment is best-effort, and a rejected
# assignee fails the whole create — which would lose the PR over a non-critical step.
if ! PR_URL=$(gh pr create \
  --repo "$ORIGIN_SLUG" \
  --base "$DEFAULT_BRANCH" \
  --title "<title>" \
  --body "${BODY}${SHOT_SECTION}"); then
  # An OPEN PR for this branch may already exist — return that URL instead of an error.
  # List with --state open. A CLOSED or MERGED PR for this branch would report a stale
  # URL as if the ship had succeeded. `gh pr view --repo <slug>` needs a PR argument and
  # fails without one, so use `gh pr list`, which filters by head. The isCrossRepository
  # filter and --base keep an open PR from another fork or into another base out of the result.
  PR_URL=$(gh pr list --repo "$ORIGIN_SLUG" --head "$BRANCH" --base "$DEFAULT_BRANCH" \
             --state open \
             --json url,isCrossRepository -q 'map(select(.isCrossRepository|not))[0].url' 2>/dev/null || true)
  [ -n "$PR_URL" ] || { echo "ABORT: branch pushed; PR not created — run: gh pr create --repo \"$ORIGIN_SLUG\" --base \"$DEFAULT_BRANCH\""; exit 1; }
  if [ "$SHOT_N" -gt 0 ]; then
    echo "WARN: screenshots not added — the PR was already open and keeps its own body"; SHOT_N=0; SHOT_OK=()
  fi
  if [ "$PUSHED" != yes ]; then
    echo "WARN: verification not posted — the PR was already open and this push carried no new commit"
  elif ! NOTE_ERR=$(gh pr comment "$PR_URL" --body "## Verification of $(git rev-parse --short HEAD)
$VERIFICATION" 2>&1 >/dev/null); then
    echo "WARN: verification comment failed — $NOTE_ERR"
  fi
fi

# dedicated post-create assign step — never blocks the ship, never fails silently
# REST, not `gh pr edit --add-assignee`: older gh versions fail that GraphQL call on
# the retired Projects (classic) field. The REST endpoint works on every gh version.
# Host, repo and number come from the PR URL, so a fork clone and GHE both resolve.
PR_HOST=$(printf '%s' "$PR_URL" | sed -E 's#^https://([^/]+)/.*#\1#')
PR_REPO=$(printf '%s' "$PR_URL" | sed -E 's#^https://[^/]+/([^/]+/[^/]+)/pull/.*#\1#')
PR_NUM=${PR_URL##*/}
GH_LOGIN=$(gh api --hostname "$PR_HOST" user -q .login 2>/dev/null || true)
if [ -z "$GH_LOGIN" ]; then
  echo "WARN: assign skipped — could not read your login (gh api user)"
elif ! ASSIGN_ERR=$(gh api --hostname "$PR_HOST" -X POST "repos/$PR_REPO/issues/$PR_NUM/assignees" \
       -f "assignees[]=$GH_LOGIN" 2>&1 >/dev/null); then
  echo "WARN: assign failed — $ASSIGN_ERR"
fi

# stderr goes straight to the output, so a gh notice never pollutes the value.
if ! PR_ASSIGNEES=$(gh pr view "$PR_URL" --json assignees -q '[.assignees[]?.login] | join(",")'); then
  echo "WARN: assignee read-back failed — see the gh error above"
  PR_ASSIGNEES=""
fi
case ",$PR_ASSIGNEES," in *",$GH_LOGIN,"*) ;; *) [ -z "$GH_LOGIN" ] || echo "WARN: assign did not stick — $GH_LOGIN is not in the read-back";; esac

# Failed and skipped images stay in place. `command` skips a user alias such as mv -i.
if [ "$SHOT_N" -gt 0 ]; then
  SHOT_DEST="$SHOT_DIR/shipped/$PR_NUM"
  if ! MV_ERR=$(command mkdir -p -- "$SHOT_DEST" 2>&1 && command mv -f -- "${SHOT_OK[@]}" "$SHOT_DEST/" 2>&1); then
    echo "WARN: screenshots embedded but not moved to $SHOT_DEST — $MV_ERR"
  fi
fi
echo "pr=$PR_URL"
echo "login=$GH_LOGIN"
echo "assignee=$PR_ASSIGNEES"
[ "$SHOT_TOTAL" -eq 0 ] || echo "screenshots=$SHOT_N"
# Return to the default branch only when this run cut the PR branch from it.
STARTED_ON_DEFAULT="<yes|no>"   # the started_on_default= value 3a printed; no in committed mode
if [ "$STARTED_ON_DEFAULT" != yes ]; then
  echo "checkout=stayed on $BRANCH (run started there)"
elif git worktree list --porcelain | grep -qxF "branch refs/heads/$DEFAULT_BRANCH"; then
  echo "checkout=stayed on $BRANCH ($DEFAULT_BRANCH is checked out in another worktree)"
elif CO_ERR=$(git checkout -q "$DEFAULT_BRANCH" 2>&1); then
  echo "checkout=$DEFAULT_BRANCH"
else
  echo "WARN: checkout of $DEFAULT_BRANCH failed — ${CO_ERR//$'\n'/ }"
  echo "checkout=stayed on $BRANCH (checkout failed)"
fi
```

The REST call self-assigns the PR to your login. The PR URL names the host, repo and number, so the assign and the read-back reach the right repo in a fork clone. It runs after the create, so a repo that lets you push but not assign still gets its PR. GitHub drops an assignee it cannot assign and still returns success, so the read-back is the real check. A failed login lookup, assign or read-back prints a `WARN:` line with the error, and the report shows `NOT set`.

**GitLab:** create the MR first, then self-assign in a **separate** step. Do NOT pass `--assignee` to `glab mr create` — it is a known silent no-op (glab injects a `/assignee` quick-action into the description instead of setting the assignee field, and when that doesn't process you get `ok created` with an empty assignee and no warning — glab issues #974/#878/#358). `glab mr update --assignee` writes the assignee field directly via the PUT update endpoint, so it actually sticks.

`glab mr update` and `glab mr view` with no IID target the MR for the current branch. You are still on the feature branch here, so they resolve correctly.

```bash
setopt NULL_GLOB 2>/dev/null || :   # zsh aborts the block on an unmatched glob, as in Phase 1
set -e
DEFAULT_BRANCH="<default-branch>"
BRANCH=$(git rev-parse --abbrev-ref HEAD)   # read, never pasted: a branch name can hold $(...)
SHOT_SH="<this skill's base directory>/scripts/pr-screenshots.sh"   # same script as the GitHub block
PUSHED="<yes|no>"   # the pushed= value 3a printed; yes in dirty mode
BODY=$(cat <<'BODY'
## Summary
- ...

## Verification

**Verified**
- ...

**Not verified**
- ...
BODY
)
# The last match wins, so an earlier copy of the heading cannot widen the section.
# The added newline lets the heading match on the first line too, as with an empty template.
VERIFICATION=$'\n'$BODY
VERIFICATION=${VERIFICATION##*$'\n## Verification\n'}
[ "$VERIFICATION" != $'\n'"$BODY" ] && [ -n "$(printf '%s' "$VERIFICATION" | tr -d '[:space:]')" ] && ! printf '%s\n' "$VERIFICATION" | grep -qxF -- '- ...' || { echo "ABORT: PR body has no filled ## Verification section — add it, then re-run this block"; exit 1; }

SHOT_DIR=$(git rev-parse --git-path ui-screenshots)
case "$SHOT_DIR" in /*) ;; *) SHOT_DIR="$PWD/$SHOT_DIR" ;; esac
SHOT_N=0; SHOT_IMG=(); SHOT_OK=(); SHOT_SECTION=""; OPEN_MR=""
for F in "$SHOT_DIR"/*; do
  [ -f "$F" ] || continue
  case "${F##*/}" in *.[pP][nN][gG]|*.[jJ][pP][gG]|*.[jJ][pP][eE][gG]|*.[gG][iI][fF]|*.[wW][eE][bB][pP]) SHOT_IMG+=("$F") ;; esac
done
SHOT_TOTAL=${#SHOT_IMG[@]}
# Checked before the upload: an open MR keeps its own description, so an upload would publish an unused image.
# Guarded: a glab without `mr list -F json` finds nothing here, and the post-create check still warns.
if [ "$SHOT_TOTAL" -gt 0 ]; then
  OPEN_MR=$(glab mr list --source-branch "$BRANCH" --target-branch "$DEFAULT_BRANCH" -F json 2>/dev/null \
              | jq -r '.[0].web_url // empty' 2>/dev/null || true)
fi
if [ -n "$OPEN_MR" ]; then
  echo "WARN: screenshots not added — an open MR for this branch keeps its own description, nothing uploaded"; SHOT_IMG=()
fi
if [ "${#SHOT_IMG[@]}" -gt 0 ]; then
  SHOT_OKF=$(mktemp)
  SHOT_FLAGS=()   # add --public-ok only when the user or a project rule says the images show fixture data and may be public
  # The script prints the "## Screenshots" block on stdout and WARN lines on stderr. Exit 3 means a public repo.
  SHOT_MD=$(bash "$SHOT_SH" ${SHOT_FLAGS[@]+"${SHOT_FLAGS[@]}"} --ok-file "$SHOT_OKF" "${SHOT_IMG[@]}") || SHOT_MD=""
  if [ -n "$SHOT_MD" ]; then
    SHOT_SECTION=$(printf '\n\n%s' "$SHOT_MD")
    while IFS= read -r F; do SHOT_OK+=("$F"); done < "$SHOT_OKF"
    SHOT_N=${#SHOT_OK[@]}
  fi
  rm -f "$SHOT_OKF"
fi

MR_CREATED=1
glab mr create \
  --target-branch "$DEFAULT_BRANCH" \
  --title "<title>" \
  --description "${BODY}${SHOT_SECTION}" \
  --fill=false || MR_CREATED=0   # an MR may already exist — the read-back below settles it

# self-assign target (best-effort). `.username // empty` yields "" on any lookup failure
# (error response, 401, missing field), so a failed lookup skips the assign with a warning.
GLAB_USER=$(glab api user 2>/dev/null | jq -r '.username // empty') || GLAB_USER=""
if [ -z "$GLAB_USER" ]; then
  echo "WARN: assign skipped — could not read your username (glab api user)"
elif ! ASSIGN_ERR=$(glab mr update --assignee "$GLAB_USER" 2>&1 >/dev/null); then
  echo "WARN: assign failed — $ASSIGN_ERR"   # dedicated assign step — never blocks the ship
fi

MR_JSON=$(glab mr view -F json 2>/dev/null || true)
# Guarded for the same reason as the assignee read-back below. jq exits 5 on non-JSON
# input, which under set -e would kill the block AFTER the MR was created, with no
# ABORT line and no recovery command.
MR_URL=$(printf '%s' "$MR_JSON" | jq -r '.web_url // empty' 2>/dev/null || true)
# glab also resolves a closed or merged MR for the branch. After a failed create, only an open one counts.
MR_STATE=$(printf '%s' "$MR_JSON" | jq -r '.state // empty' 2>/dev/null || true)
[ "$MR_CREATED" = 1 ] || [ "$MR_STATE" = opened ] || MR_URL=""
MR_IID=$(printf '%s' "$MR_JSON" | jq -r '.iid // empty' 2>/dev/null || true)
[ -n "$MR_URL" ] || { echo "ABORT: branch pushed; MR not created — run: glab mr create --target-branch \"$DEFAULT_BRANCH\" --fill=false"; exit 1; }
if [ "$MR_CREATED" = 0 ] && [ "$SHOT_N" -gt 0 ]; then
  echo "WARN: screenshots not added — the MR was already open and keeps its own description"; SHOT_N=0; SHOT_OK=()
fi
if [ "$MR_CREATED" = 0 ] && [ "$PUSHED" != yes ]; then
  echo "WARN: verification not posted — the MR was already open and this push carried no new commit"
elif [ "$MR_CREATED" = 0 ] && ! NOTE_ERR=$(glab mr note "$MR_IID" -m "## Verification of $(git rev-parse --short HEAD)
$VERIFICATION" 2>&1 >/dev/null); then
  echo "WARN: verification comment failed — $NOTE_ERR"
fi
# `.assignees[]?` — the `?` matters. On an MR with no assignees the field is null, and a
# bare `.assignees[]` exits 5 ("Cannot iterate over null"), which under `set -e` would kill
# this block AFTER the MR was already created. Assignment must never block the ship.
GLAB_ASSIGNEES=$(printf '%s' "$MR_JSON" | jq -r '[.assignees[]?.username] | join(",")' 2>/dev/null || true)

# Failed and skipped images stay in place. `command` skips a user alias such as mv -i.
if [ "$SHOT_N" -gt 0 ]; then
  SHOT_DEST="$SHOT_DIR/shipped/$MR_IID"
  if [ -z "$MR_IID" ]; then
    echo "WARN: screenshots embedded but not moved — could not read the MR number"
  elif ! MV_ERR=$(command mkdir -p -- "$SHOT_DEST" 2>&1 && command mv -f -- "${SHOT_OK[@]}" "$SHOT_DEST/" 2>&1); then
    echo "WARN: screenshots embedded but not moved to $SHOT_DEST — $MV_ERR"
  fi
fi

echo "pr=$MR_URL"
echo "login=$GLAB_USER"
echo "assignee=$GLAB_ASSIGNEES"
[ "$SHOT_TOTAL" -eq 0 ] || echo "screenshots=$SHOT_N"
# Return to the default branch only when this run cut the PR branch from it.
STARTED_ON_DEFAULT="<yes|no>"   # the started_on_default= value 3a printed; no in committed mode
if [ "$STARTED_ON_DEFAULT" != yes ]; then
  echo "checkout=stayed on $BRANCH (run started there)"
elif git worktree list --porcelain | grep -qxF "branch refs/heads/$DEFAULT_BRANCH"; then
  echo "checkout=stayed on $BRANCH ($DEFAULT_BRANCH is checked out in another worktree)"
elif CO_ERR=$(git checkout -q "$DEFAULT_BRANCH" 2>&1); then
  echo "checkout=$DEFAULT_BRANCH"
else
  echo "WARN: checkout of $DEFAULT_BRANCH failed — ${CO_ERR//$'\n'/ }"
  echo "checkout=stayed on $BRANCH (checkout failed)"
fi
```

The read-back makes a silent assign failure visible in the Phase 4 report, instead of a manual surprise later. It never blocks the ship.

#### GitHub-only fork fallback (push denied in 3a)

If the 3a push fails **specifically because you lack write access** — stderr matches `Permission to .* denied`, `Write access to repository not granted`, or `The requested URL returned error: 403` — do NOT abort and do NOT retry with any bypass flag. This is not a bypass; it routes the branch to a legitimate alternate destination. Fork the upstream, push there, and open the PR against the upstream repo. All of it in one block:

```bash
setopt NULL_GLOB 2>/dev/null || :   # zsh aborts the block on an unmatched glob, as in Phase 1
set -e
DEFAULT_BRANCH="<default-branch>"
BRANCH="<branch-from-3a>"   # 3a echoed `branch=` before the push, so this value is known
BODY=$(cat <<'BODY'
## Summary
- ...

## Verification

**Verified**
- ...

**Not verified**
- ...
BODY
)
# The last match wins, so an earlier copy of the heading cannot widen the section.
# The added newline lets the heading match on the first line too, as with an empty template.
VERIFICATION=$'\n'$BODY
VERIFICATION=${VERIFICATION##*$'\n## Verification\n'}
[ "$VERIFICATION" != $'\n'"$BODY" ] && [ -n "$(printf '%s' "$VERIFICATION" | tr -d '[:space:]')" ] && ! printf '%s\n' "$VERIFICATION" | grep -qxF -- '- ...' || { echo "ABORT: PR body has no filled ## Verification section — add it, then re-run this block"; exit 1; }

# This path uploads no screenshots: a ref pushed to the fork would hold them, not the upstream.
SHOT_DIR=$(git rev-parse --git-path ui-screenshots)
case "$SHOT_DIR" in /*) ;; *) SHOT_DIR="$PWD/$SHOT_DIR" ;; esac
SHOT_TOTAL=0
for F in "$SHOT_DIR"/*; do
  [ -f "$F" ] || continue
  case "${F##*/}" in *.[pP][nN][gG]|*.[jJ][pP][gG]|*.[jJ][pP][eE][gG]|*.[gG][iI][fF]|*.[wW][eE][bB][pP]) SHOT_TOTAL=$((SHOT_TOTAL+1)) ;; esac
done
[ "$SHOT_TOTAL" -eq 0 ] || echo "WARN: screenshots skipped — the fork path does not upload them, $SHOT_TOTAL left in $SHOT_DIR"

# Look the upstream slug up HERE, not in Phase 1 — this path is almost never taken.
# Capture it BEFORE `gh repo fork` to be safe. `--remote-name fork` keeps origin on
# upstream (it suppresses the default origin -> upstream rename), so the lookup is
# correct before and after the fork — but before removes all doubt.
ORIGIN_SLUG=$(gh repo view --json nameWithOwner -q .nameWithOwner) \
  || { echo "ABORT: cannot resolve the upstream repo — run: gh repo view --json nameWithOwner"; exit 1; }

# Capture the login once and reuse it. Inside an `echo` argument a failure is invisible
# even under set -e — `echo "fork=$(false)/repo"` prints `fork=/repo` and exits 0.
LOGIN=$(gh api user -q .login) \
  || { echo "ABORT: cannot resolve your GitHub login — run: gh api user -q .login"; exit 1; }

# Create the fork in your account, add it as a separate remote "fork".
gh repo fork --remote --remote-name fork --clone=false
if [ "$(git ls-remote fork "refs/heads/$BRANCH" | cut -f1)" = "$(git rev-parse HEAD)" ]; then PUSHED=no; else PUSHED=yes; fi
git push -u fork "$BRANCH"

# Target the upstream repo explicitly and set the head to your fork. Without
# --repo/--head, `gh pr create` prompts interactively and breaks the one-shot flow.
# Do NOT pass --assignee here — you typically lack assign rights on a repo you
# cannot push to, and it would fail the create.
if ! PR_URL=$(gh pr create \
  --repo "$ORIGIN_SLUG" \
  --base "$DEFAULT_BRANCH" \
  --head "$LOGIN:$BRANCH" \
  --title "<title>" \
  --body "$BODY"); then
  # `gh pr view --repo <slug>` REQUIRES a PR argument and always fails without one
  # ("argument required when using the --repo flag"), so look the open PR up with
  # `gh pr list`. Its --head takes a bare branch name, never `owner:branch`, so filter the owner in jq.
  PR_URL=$(gh pr list --repo "$ORIGIN_SLUG" --head "$BRANCH" --base "$DEFAULT_BRANCH" --state open \
             --json url,headRepositoryOwner -q "map(select(.headRepositoryOwner.login==\"$LOGIN\"))[0].url" 2>/dev/null || true)
  [ -n "$PR_URL" ] || { echo "ABORT: branch pushed to fork; PR not created — run: gh pr create --repo \"$ORIGIN_SLUG\" --base \"$DEFAULT_BRANCH\" --head \"$LOGIN:$BRANCH\""; exit 1; }
  if [ "$PUSHED" != yes ]; then
    echo "WARN: verification not posted — the PR was already open and this push carried no new commit"
  elif ! NOTE_ERR=$(gh pr comment "$PR_URL" --body "## Verification of $(git rev-parse --short HEAD)
$VERIFICATION" 2>&1 >/dev/null); then
    echo "WARN: verification comment failed — $NOTE_ERR"
  fi
fi

# best-effort self-assign over REST, same as the origin path. You often lack assign
# rights on the upstream repo, so expect a WARN line or an empty read-back here.
PR_HOST=$(printf '%s' "$PR_URL" | sed -E 's#^https://([^/]+)/.*#\1#')
PR_NUM=${PR_URL##*/}
if ! ASSIGN_ERR=$(gh api --hostname "$PR_HOST" -X POST "repos/$ORIGIN_SLUG/issues/$PR_NUM/assignees" \
       -f "assignees[]=$LOGIN" 2>&1 >/dev/null); then
  echo "WARN: assign failed — $ASSIGN_ERR"
fi

# Address the PR by URL. The URL carries the repo, so --repo is neither needed nor allowed.
# stderr goes straight to the output, so a gh notice never pollutes the value.
if ! PR_ASSIGNEES=$(gh pr view "$PR_URL" --json assignees -q '[.assignees[]?.login] | join(",")'); then
  echo "WARN: assignee read-back failed — see the gh error above"
  PR_ASSIGNEES=""
fi
case ",$PR_ASSIGNEES," in *",$LOGIN,"*) ;; *) echo "WARN: assign did not stick — $LOGIN is not in the read-back";; esac
echo "pr=$PR_URL"
echo "login=$LOGIN"
echo "assignee=$PR_ASSIGNEES"
echo "fork=$LOGIN/${ORIGIN_SLUG#*/}"
[ "$SHOT_TOTAL" -eq 0 ] || echo "screenshots=0"
# Return to the default branch only when this run cut the PR branch from it.
STARTED_ON_DEFAULT="<yes|no>"   # the started_on_default= value 3a printed; no in committed mode
if [ "$STARTED_ON_DEFAULT" != yes ]; then
  echo "checkout=stayed on $BRANCH (run started there)"
elif git worktree list --porcelain | grep -qxF "branch refs/heads/$DEFAULT_BRANCH"; then
  echo "checkout=stayed on $BRANCH ($DEFAULT_BRANCH is checked out in another worktree)"
elif CO_ERR=$(git checkout -q "$DEFAULT_BRANCH" 2>&1); then
  echo "checkout=$DEFAULT_BRANCH"
else
  echo "WARN: checkout of $DEFAULT_BRANCH failed — ${CO_ERR//$'\n'/ }"
  echo "checkout=stayed on $BRANCH (checkout failed)"
fi
```

`gh repo fork` is idempotent — if the fork already exists it just (re)adds the remote and exits 0.

Rules for this fallback:

- **No screenshots.** The images would have to live in the fork, so this path uploads none. It prints one `WARN:` line when the directory holds any, and leaves them in place.
- **GitHub only.** On GitLab, a push-denied error aborts (`no write access — fork fallback is GitHub-only`); the fork+MR model differs and is out of scope.
- A push failure that is NOT an access/permission error (non-fast-forward, network, pre-push hook) still aborts per the normal rule.
- Record that the fork path was taken, so Phase 4 adds the `fork:` line.

## Phase 4 — Report

Print these lines to chat:

```
branch:    <branch-name>
commit:    <short-sha>  <subject>
pr:        <url>
assignee:  <you>            # or:  NOT set — assign manually
checkout:  <default-branch>      # or:  stayed on <branch> (<reason>)
screenshots: <n> embedded  # only when Phase 3b printed `screenshots=`
```

Fill every value from the variables Phase 3a and Phase 3b already echoed — `branch=`, `commit=`, `pr=`, `login=`, `assignee=`, `checkout=`, `screenshots=` when printed, and `fork=` on the fork path. The subject beside the short SHA is the one you wrote in Phase 2; you already have it. Make no fresh call.

The `assignee:` line is mandatory and must reflect the read-back, not the intent — so a silent assign failure is visible here, not discovered later. If the `login=` value is in the `assignee=` value, print it. Otherwise print `assignee: NOT set — assign manually`. Phase 3b printed `WARN:` lines → print each one verbatim after the last of the `assignee:`, `checkout:` and `screenshots:` lines.

If the GitHub fork fallback was used, add its `fork=` value as a line, so the user sees where the branch lives:

```
fork:      <your-login>/<repo>
```

Nothing else. No trailing summary, no narrative paragraph.

## Hard rules (never violate)

- Never `--no-verify` / `--no-gpg-sign` — pre-commit hooks must run.
- Never `--amend` — always a new commit, even after a hook failure.
- Never `--force` / `--force-with-lease`.
- Never `git add -A` / `git add .` — stage by explicit path.
- Never auto-install `gh`, `glab`, or anything else — ask the user first.
- Never push to the default branch.
- Never push to a remote other than `origin` — the only exception is the GitHub fork fallback (remote `fork`) after an access-denied push. Even then, never `--force`.
- Never swallow stderr in Phase 3a. Hook and push errors must reach the user verbatim.
- Pass only image files from the top level of `$(git rev-parse --git-path ui-screenshots)/` to the screenshot script. Never stage or commit a screenshot on the PR branch.
- The `refs/ui-screenshots/…` push is a new non-branch ref per run, never a branch force-push. Never `--force` it either.
- Self-assignment is best-effort — never let it abort the ship. Opening the PR/MR is the critical step; a failed or empty assignee lookup does not fail the ship. But it must be a dedicated post-create step whose result is read back and reported (Phase 4), and every failure prints a `WARN:` line — never `|| true` with the error discarded. Never pass an assignee to the create itself: on GitHub `gh pr create --assignee` fails the whole create when the assignee is rejected, and on GitLab `glab mr create --assignee` is a silent no-op. Assign after the create with the REST call `gh api -X POST repos/<owner>/<repo>/issues/<n>/assignees` (never `gh pr edit --add-assignee`, which fails on older gh) or `glab mr update --assignee`.

## Failure modes (abort with a one-line reason)

| Condition | Message |
|---|---|
| Not in a git work tree | `not a git repository` |
| Detached HEAD | `detached HEAD — checkout a branch first` |
| Active rebase/merge/cherry-pick | `<operation> in progress — finish or abort it first` |
| Working tree clean and branch not ahead of the default branch (or on it) | `no changes to commit` |
| Working tree clean and default branch unknown | `default branch unknown — ask the user, then re-run` |
| Working tree clean and no local `origin/<default>` ref | `no local ref for origin/<default> — run: git fetch origin <default>` |
| No `origin` remote | `no origin remote configured` |
| `origin` URL has no `host/owner/repo` path | `cannot read host/owner/repo from origin URL: <url>` (credentials removed). Also fires for a GitHub path that is not `owner/repo` |
| Unsupported provider host | `unsupported remote host: <host>` |
| `origin` fetch and push URLs differ after host+path normalization | `origin fetch and push point at different repos — push goes to <url>` (credentials removed) |
| Revert or sequencer operation in progress | `<operation> in progress — finish or abort it first` |
| Provider CLI not installed | `<gh\|glab> not installed` |
| Default branch detection failed | ask the user once |
| Secret-pattern path | dirty mode, only change: abort and ask the user; committed mode, any pushed path: `committed file looks like a secret: <path> — confirm to proceed` |
| A path to stage or push is over 10 MB | `file larger than 10 MB: <path>` (committed mode: `committed file larger than 10 MB: <path>`) |
| A path to stage is an untracked directory | `untracked directory, not a file: <path>` |
| Pre-commit hook failure | surface the hook's error verbatim and stop |
| Push denied — no write access (GitHub) | fork upstream, push to `fork`, open cross-repo PR (not an error) |
| Push denied — no write access (GitLab) | `no write access — fork fallback is GitHub-only` |
| Push fails for any other reason | surface the git error and stop |
| Existing **open** PR/MR for branch | return existing URL (not an error), with the verification of the new push as a comment |
| PR body has no `## Verification` section, an empty one, or one with an unfilled `- ...` bullet | `PR body has no filled ## Verification section — add it, then re-run this block` |
| Screenshot skipped, refused (public repo) or upload failed | `WARN: screenshots …` or the script's `screenshots refused: …` reason, and the PR/MR still opens (not an error) |
| `git status` failed | `git status failed` |
| No branch name derived | `no branch name derived` |
| Default branch unknown at Phase 3a | `default branch unknown — ask the user, then re-run` |
| Derived branch equals the default branch | `refusing to commit to the default branch` |
| Committed mode on the default branch at Phase 3a | `refusing to push the default branch` |
| Committed mode cannot list the commits to push | `cannot list the commits to push` |
| PR creation failed after push | `branch pushed; PR not created — run: gh pr create --repo <slug> --base <default>` (GitLab: `branch pushed; MR not created — run: glab mr create --target-branch <default> --fill=false`) |
| PR creation failed after a fork push | `branch pushed to fork; PR not created — run: gh pr create --repo <slug> --base <default> --head <login>:<branch>` |
| Upstream slug lookup failed on the fork path | `cannot resolve the upstream repo — run: gh repo view --json nameWithOwner` |
| GitHub login lookup failed on the fork path | `cannot resolve your GitHub login — run: gh api user -q .login` |
| Checkout of the default branch fails after the PR/MR opens | `WARN: checkout of <default> failed — <git error>`, the checkout stays on the PR branch, and the ship still succeeds (not an error) |

The two `PR creation failed after …` rows matter because the commit and the push already landed. A second `/ship-pr` run repairs both — the tree is clean and the branch is ahead of the default branch, so the run enters committed mode, the push is a no-op, and Phase 3b opens the PR. Always give the user the recovery command as well. An expired or missing CLI login is the common cause; `gh auth login` or `glab auth login` fixes it, then either the recovery command or a fresh `/ship-pr` run opens the PR.

The `Upstream slug lookup failed` row is different: it fires on the fork path before the fork push, so nothing has reached any remote yet. Do not tell the user a branch was pushed.
