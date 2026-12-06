#!/usr/bin/env bash
# Upload UI screenshots for a PR or MR and print a markdown block to embed in its body.
# Usage: pr-screenshots.sh [--public-ok] [--ok-file <path>] <image>...
# Run inside the repo, on the PR head branch. Images may come from any folder.
# stdout: the "## Screenshots" block, or nothing when no image uploaded.
# stderr: WARN lines and the usage or refusal reason.
# Exit 0 when the run worked, even if some images were skipped.
# Exit 2 on a usage error or a detached HEAD. Exit 3 when the repo is public (or its visibility is unknown)
# and --public-ok is absent.
# --ok-file <path> writes the path of each uploaded image to <path>, one per line, so the
# caller can move them after the PR or MR exists. The file is empty unless an image uploaded.
set -u

USAGE="usage: pr-screenshots.sh [--public-ok] [--ok-file <path>] <image>..."
PUBLIC_OK=0
OK_FILE=""
IMGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --public-ok) PUBLIC_OK=1; shift ;;
    --ok-file)
      [ $# -ge 2 ] || { echo "$USAGE" >&2; exit 2; }
      OK_FILE=$2; shift 2 ;;
    --) shift; while [ $# -gt 0 ]; do IMGS+=("$1"); shift; done ;;
    -*) echo "$USAGE (unknown option $1)" >&2; exit 2 ;;
    *) IMGS+=("$1"); shift ;;
  esac
done
if [ "${#IMGS[@]}" -eq 0 ]; then
  echo "$USAGE" >&2
  exit 2
fi
if [ -n "$OK_FILE" ] && ! : > "$OK_FILE"; then
  echo "$USAGE (cannot write --ok-file $OK_FILE)" >&2
  exit 2
fi

warn() { echo "WARN: screenshots $*" >&2; }

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { warn "not uploaded — not inside a git repository"; exit 0; }
BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null) || BRANCH=""
[ -n "$BRANCH" ] || { warn "not uploaded — cannot read the current branch"; exit 0; }
[ "$BRANCH" != HEAD ] || { warn "skipped — detached HEAD, run on the PR head branch"; exit 2; }

# Raw config value first: git remote get-url applies insteadOf rewrites, which hide the host.
ORIGIN_URL=$(git config --get remote.origin.url 2>/dev/null || true)
[ -n "$ORIGIN_URL" ] || ORIGIN_URL=$(git remote get-url origin 2>/dev/null || true)
[ -n "$ORIGIN_URL" ] || { warn "not uploaded — no origin remote configured"; exit 0; }
# host/owner/repo from the URL text alone, no network call.
SLUG=$(printf '%s' "$ORIGIN_URL" | sed -E 's#^([a-zA-Z0-9+.-]+://)([^/@]*@)?([^/:]+):[0-9]+/#\1\2\3/#; s#^[a-zA-Z0-9+.-]+://##; s#^[^/@]*@##; s#:#/#; s#/+$##; s#\.git$##')
HOST=${SLUG%%/*}
case "$SLUG" in */*/*) ;; *) warn "not uploaded — cannot read host/owner/repo from the origin URL"; exit 0 ;; esac
case "$HOST" in
  github.com|*.github.*) PROVIDER=gh ;;
  gitlab.com|*gitlab*)   PROVIDER=glab ;;
  *) warn "not uploaded — unsupported remote host: $HOST"; exit 0 ;;
esac
command -v "$PROVIDER" >/dev/null 2>&1 || { warn "not uploaded — $PROVIDER not installed"; exit 0; }
if [ "$PROVIDER" = glab ]; then
  command -v jq >/dev/null 2>&1 || { warn "not uploaded — jq not installed"; exit 0; }
fi

# Refuse a public repo: a screenshot there is public and permanent. Unknown counts as public.
if [ "$PUBLIC_OK" -eq 0 ]; then
  if [ "$PROVIDER" = gh ]; then
    VIS=$(gh repo view "$SLUG" --json visibility -q .visibility 2>/dev/null || true)
  else
    VIS=$(glab api projects/:id 2>/dev/null | jq -r '.visibility // empty' 2>/dev/null || true)
  fi
  VIS=$(printf '%s' "$VIS" | tr '[:upper:]' '[:lower:]')
  case "$VIS" in
    private|internal) ;;
    public) echo "WARN: screenshots refused: $SLUG is a public repo, so each image would be public and permanent. Pass --public-ok if the images show fixture data." >&2; exit 3 ;;
    *) echo "WARN: screenshots refused: cannot read the visibility of $SLUG. Pass --public-ok if the repo may hold public images." >&2; exit 3 ;;
  esac
fi

# Filter the inputs: name, type, size. Each skip prints one WARN line.
OK=()
SEEN="
"
for F in "${IMGS[@]}"; do
  NAME=${F##*/}
  # The name goes unescaped into a tree entry, a URL and markdown.
  case "$NAME" in *[!A-Za-z0-9._-]*|"") warn "skipped $NAME — unsafe character in the name"; continue ;; esac
  case "$NAME" in
    *.[pP][nN][gG]|*.[jJ][pP][gG]|*.[jJ][pP][eE][gG]|*.[gG][iI][fF]|*.[wW][eE][bB][pP]) ;;
    *) warn "skipped $NAME — not a png, jpg, jpeg, gif or webp file"; continue ;;
  esac
  if [ -L "$F" ]; then warn "skipped $NAME — a symlink, not a file"; continue; fi
  if [ ! -f "$F" ]; then warn "skipped $NAME — not a regular file"; continue; fi
  SIZE=$(wc -c < "$F" | tr -d ' ')
  if [ "$SIZE" -gt 10485760 ]; then warn "skipped $NAME — larger than 10 MB"; continue; fi
  case "$SEEN" in *"
$NAME
"*) warn "skipped $NAME — another image has the same file name"; continue ;; esac
  SEEN="${SEEN}${NAME}
"
  OK+=("$F")
done
[ "${#OK[@]}" -gt 0 ] || exit 0

SECTION=""
UPLOADED=()
if [ "$PROVIDER" = gh ]; then
  TAB=$(printf '\t')
  NL='
'
  TREE_IN=""
  BLOBBED=()
  for F in "${OK[@]}"; do
    NAME=${F##*/}
    # --no-filters: a repo that routes images through LFS would otherwise store a pointer.
    BLOB=$(git hash-object -w --no-filters -- "$F") \
      || { warn "skipped $NAME — git hash-object failed, see the error above"; continue; }
    TREE_IN="${TREE_IN}100644 blob ${BLOB}${TAB}${NAME}${NL}"
    BLOBBED+=("$F")
  done
  [ "${#BLOBBED[@]}" -gt 0 ] || exit 0
  # An orphan commit built from objects only: the index and the working tree never change.
  # The ref carries the commit sha, so each run pushes a NEW ref and never needs --force.
  SAFE_BRANCH=$(printf '%s' "$BRANCH" | tr -c 'A-Za-z0-9._-' '-')
  if ! TREE=$(printf '%s' "$TREE_IN" | git mktree) \
     || ! SHA=$(git commit-tree "$TREE" -m "ui screenshots for $BRANCH"); then
    warn "not uploaded — git mktree or commit-tree failed, see the error above"; exit 0
  fi
  REF="refs/ui-screenshots/${SAFE_BRANCH}/${SHA}"
  git check-ref-format "$REF" || { warn "not uploaded — invalid ref name $REF"; exit 0; }
  if ! PUSH_ERR=$(git push origin "${SHA}:${REF}" 2>&1); then
    warn "not uploaded — $PUSH_ERR"; exit 0
  fi
  for F in "${BLOBBED[@]}"; do
    NAME=${F##*/}
    SECTION=$(printf '%s\n\n![%s](https://%s/blob/%s/%s?raw=true)' "$SECTION" "$NAME" "$SLUG" "$SHA" "$NAME")
    UPLOADED+=("$F")
  done
else
  for F in "${OK[@]}"; do
    NAME=${F##*/}
    # --form sends multipart. -F would send the file as a text field, which the endpoint rejects.
    # stdout only: stderr goes straight to the caller, so a glab notice never corrupts the JSON.
    UP_JSON=$(glab api --method POST projects/:id/uploads --form "file=@$F") \
      || { warn "upload failed for $NAME — see the glab error above"; continue; }
    UP_MD=$(printf '%s' "$UP_JSON" | jq -r '.markdown // empty' 2>/dev/null || true)
    [ -n "$UP_MD" ] || { warn "upload of $NAME returned no markdown — $(printf '%s' "$UP_JSON" | head -c 300)"; continue; }
    SECTION=$(printf '%s\n\n%s' "$SECTION" "$UP_MD")
    UPLOADED+=("$F")
  done
fi

[ "${#UPLOADED[@]}" -gt 0 ] || exit 0
if [ -n "$OK_FILE" ]; then
  printf '%s\n' "${UPLOADED[@]}" > "$OK_FILE"
fi
printf '## Screenshots%s\n' "$SECTION"
exit 0
