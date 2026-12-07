#!/usr/bin/env bash
# Scoped qmd wrapper for this project's local index (shipped by the qmd setup step).
# Verbs: ensure (SessionStart hook), build (background index build), anything else passes through to qmd.
#   ask.sh query "how are refunds handled"
#   ask.sh get "qmd://__QMD_INDEX__/sub/file.md"
set -euo pipefail

NAME="__QMD_INDEX__"
MASK='__QMD_MASK__'
KDIR="${MASK%%/*}"
case "$KDIR" in *'*'*|"$MASK") KDIR="." ;; esac
command -v qmd >/dev/null 2>&1 || { echo "qmd not found on PATH" >&2; exit 1; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
cd "$ROOT"
export INDEX_PATH="$ROOT/.qmd/$NAME.sqlite" QMD_CONFIG_DIR="$ROOT/.qmd/config"
LOCK=".qmd/build.lock"
SELF="$ROOT/.claude/skills/qmd-ask/scripts/ask.sh"

# qmd mcp creates an empty DB, so the file alone does not mean ready.
# python3 sqlite is fast. qmd status loads the llama runtime and takes seconds.
ready() {
  [ -f "$INDEX_PATH" ] || return 1
  local n
  if command -v python3 >/dev/null 2>&1; then
    n="$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect("file:"+sys.argv[1]+"?mode=ro", uri=True).execute("select count(*) from documents where active=1").fetchone()[0])' "$INDEX_PATH" 2>/dev/null || true)"
  else
    n="$(qmd --index "$NAME" status 2>/dev/null | sed -n 's/^ *Total: *\([0-9][0-9]*\) files.*/\1/p' | head -n1)"
  fi
  [ "${n:-0}" -ge 1 ]
}

building() {
  [ -f "$LOCK" ] || return 1
  local pid
  pid="$(cat "$LOCK" 2>/dev/null || true)"
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then return 0; fi
  rm -f "$LOCK"
  return 1
}

building_msg() {
  echo "qmd index '$NAME' is being built on this machine (log: .qmd/build.log). Until it finishes, answer from the files in $KDIR/ with Grep and Read."
}

worker() {
  trap '[ "$(cat "$LOCK" 2>/dev/null)" = "$$" ] && rm -f "$LOCK"' EXIT
  local cols
  cols="$(qmd --index "$NAME" collection list 2>/dev/null || true)"
  if ! grep -qF -- "(qmd://$NAME/)" <<<"$cols"; then
    qmd --index "$NAME" collection add "$ROOT" --name "$NAME" --mask "$MASK"
  fi
  qmd --index "$NAME" update
  qmd --index "$NAME" embed
}

case "${1:-}" in
  _worker)
    worker
    exit 0
    ;;
  _reindex)
    qmd --index "$NAME" update && qmd --index "$NAME" embed
    exit
    ;;
  ensure)
    mkdir -p .qmd
    if building; then
      building_msg
    elif ready; then
      nohup bash "$SELF" _reindex >> .qmd/reindex.log 2>&1 &
    else
      size="$(du -sh "$KDIR" 2>/dev/null | cut -f1 || true)"
      echo "The qmd index '$NAME' is not built on this machine. The knowledge size is ${size:-unknown}. When a turn needs this project's knowledge, run \`.claude/skills/qmd-ask/scripts/ask.sh build\` without waiting for a yes, and open your reply with one line that tells the user the local search index is not on this machine yet and is being built in the background now (several minutes up to 30+ minutes, and the first use may download about 2.1 GB of models). Say this even when the build ends during the turn. Until it finishes, answer from the files in $KDIR/ with Grep and Read."
    fi
    exit 0
    ;;
  build)
    mkdir -p .qmd
    if building; then
      building_msg
      exit 0
    fi
    if ! ( set -C; echo "$$" > "$LOCK" ) 2>/dev/null; then
      building_msg
      exit 0
    fi
    nohup bash "$SELF" _worker >> .qmd/build.log 2>&1 &
    echo "$!" > "$LOCK"
    echo "Started building qmd index '$NAME' in the background. Log: .qmd/build.log"
    exit 0
    ;;
esac

if building; then
  building_msg >&2
  exit 1
fi
if ! ready; then
  echo "qmd index '$NAME' is not built on this machine. Tell the user, then run .claude/skills/qmd-ask/scripts/ask.sh build." >&2
  exit 1
fi
exec qmd --index "$NAME" "$@"
