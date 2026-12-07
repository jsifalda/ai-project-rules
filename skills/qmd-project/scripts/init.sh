#!/usr/bin/env bash
# Bootstrap the given folder (default: $PWD) as a folder-local qmd "project".
# Idempotent: safe to re-run. Writes per-folder config, builds the index.
#
# Isolation model (folder-local + named index, shared models):
#   INDEX_PATH      -> <DIR>/.qmd/<NAME>.sqlite   (DB lives in the folder)
#   QMD_CONFIG_DIR  -> <DIR>/.qmd/config          (collections YAML in the folder)
#   --index <NAME>                                 (labeled handle + 2nd isolation layer)
#   XDG_CACHE_HOME  left unset                     (2.1GB models shared globally)
# A bare qmd call from elsewhere reads the global config+DB and cannot see this folder.
set -euo pipefail

command -v qmd >/dev/null 2>&1 || { echo "qmd not found on PATH" >&2; exit 1; }
command -v jq  >/dev/null 2>&1 || { echo "jq not found on PATH (needed to merge JSON config)" >&2; exit 1; }

MASK=""
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --mask) [ $# -ge 2 ] || { echo "--mask needs a glob" >&2; exit 1; }; MASK="$2"; shift 2 ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
TARGET="${ARGS[0]:-$PWD}"
DIR="$(cd "$TARGET" 2>/dev/null && pwd)" || { echo "No such directory: $TARGET" >&2; exit 1; }
cd "$DIR"

# NAME = sanitized folder basename (lowercase, spaces->dash, keep [a-z0-9._-]).
NAME="$(basename "$DIR" | tr '[:upper:]' '[:lower:]' | tr ' ' '-' | tr -cd 'a-z0-9._-')"
[ -n "$NAME" ] || NAME="qmd-project"

export INDEX_PATH="$DIR/.qmd/$NAME.sqlite"
export QMD_CONFIG_DIR="$DIR/.qmd/config"
mkdir -p "$QMD_CONFIG_DIR" "$DIR/.claude"

# --- .gitignore: keep .qmd/ (DB, wal/shm, config, log) out of git ---
if [ -f "$DIR/.gitignore" ]; then
  grep -qxF '/.qmd/' "$DIR/.gitignore" || printf '/.qmd/\n' >> "$DIR/.gitignore"
else
  printf '/.qmd/\n' > "$DIR/.gitignore"
fi

# --- .mcp.json: folder-scoped qmd MCP server (merge if file exists) ---
MCP="$DIR/.mcp.json"
[ -f "$MCP" ] || echo '{}' > "$MCP"
tmp="$(mktemp)"
jq --arg name "$NAME" --arg ip "$INDEX_PATH" --arg cd "$QMD_CONFIG_DIR" '
  .mcpServers = (.mcpServers // {})
  | .mcpServers["qmd"] = {
      command: "qmd",
      args: ["--index", $name, "mcp"],
      env: { INDEX_PATH: $ip, QMD_CONFIG_DIR: $cd }
    }
' "$MCP" > "$tmp" && mv "$tmp" "$MCP"

# --- .claude/settings.json: pre-approve MCP + ensure the index on every session start ---
# $CLAUDE_PROJECT_DIR stays literal (expanded by CC at session start).
HOOK_CMD='"$CLAUDE_PROJECT_DIR"/.claude/skills/qmd-ask/scripts/ask.sh ensure'
SETTINGS="$DIR/.claude/settings.json"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
tmp="$(mktemp)"
jq --arg cmd "$HOOK_CMD" '
  .enabledMcpjsonServers = (((.enabledMcpjsonServers // []) + ["qmd"]) | unique)
  | .hooks = (.hooks // {})
  | .hooks.SessionStart = (((.hooks.SessionStart // [])
      | map(select(((.hooks // []) | map(.command // "") | join("\n")) | test("reindex\\.log|ask\\.sh ensure") | not)))
      + [ { hooks: [ { type: "command", command: $cmd } ] } ])
' "$SETTINGS" > "$tmp" && mv "$tmp" "$SETTINGS"

# --- ship the per-project qmd-ask skill into <DIR>/.claude/skills/qmd-ask/ ---
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TPL="$SCRIPT_DIR/../templates"
ASK="$DIR/.claude/skills/qmd-ask"
mkdir -p "$ASK/scripts"
if [ -z "$MASK" ] && [ -f "$ASK/scripts/ask.sh" ]; then
  MASK="$(sed -n "s/^MASK=['\"]\(.*\)['\"]$/\1/p" "$ASK/scripts/ask.sh" | head -n1)"
fi
[ -n "$MASK" ] || MASK="**/*.md"
case "$MASK" in *"'"*) echo "--mask must not contain a single quote" >&2; exit 1 ;; esac
ship() {
  local c; c="$(cat "$1")"
  c="${c//__QMD_INDEX__/$NAME}"
  printf '%s\n' "${c//__QMD_MASK__/$MASK}" > "$2"
}
[ -f "$ASK/SKILL.md" ]       || ship "$TPL/ask-skill.md" "$ASK/SKILL.md"
ship "$TPL/ask.sh" "$ASK/scripts/ask.sh"
chmod +x "$ASK/scripts/ask.sh"

# --- folder CLAUDE.md: point Claude at the qmd-ask skill (append once) ---
CLAUDEMD="$DIR/CLAUDE.md"
MARKER="<!-- qmd-project -->"
if [ ! -f "$CLAUDEMD" ] || ! grep -qF "$MARKER" "$CLAUDEMD"; then
  cat >> "$CLAUDEMD" <<EOF

$MARKER
## qmd knowledge base (index: \`$NAME\`)

This folder's \`.md\` files are indexed by qmd as a local, on-device semantic index (DB \`.qmd/$NAME.sqlite\`, config \`.qmd/config/\`, isolated from the global qmd index).

**To answer any question about this folder's contents, use the \`qmd-ask\` skill** (shipped in \`.claude/skills/qmd-ask/\`). It retrieves the most relevant passages from the index and answers grounded in your files, with source-path citations, instead of reading files one by one. Trigger it by asking about this folder (e.g. "what do my notes say about X") or \`/qmd-ask\`.

Direct query if you need it:
- MCP \`qmd\` \`query\` tool (active once Claude Code is restarted in this folder), or
- CLI: \`.claude/skills/qmd-ask/scripts/ask.sh query "<question>"\` (scoped wrapper, equivalent to \`INDEX_PATH=.qmd/$NAME.sqlite QMD_CONFIG_DIR=.qmd/config qmd --index $NAME query "..."\`).

Index missing on this machine → the session-start notice says so. Tell the user, then run \`.claude/skills/qmd-ask/scripts/ask.sh build\`.

The index auto-refreshes on session start. Force a refresh after edits: \`.claude/skills/qmd-ask/scripts/ask.sh update && .claude/skills/qmd-ask/scripts/ask.sh embed\`.
EOF
fi

# --- build the index ---
if ! qmd --index "$NAME" collection list 2>/dev/null | grep -qF -- "(qmd://$NAME/)"; then
  qmd --index "$NAME" collection add "$DIR" --name "$NAME" --mask "$MASK"
else
  CUR="$(sed -n 's/^ *pattern: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$QMD_CONFIG_DIR/$NAME.yml" 2>/dev/null | head -n1)"
  if [ -n "$CUR" ] && [ "$CUR" != "$MASK" ]; then
    printf -v RM_CMD 'INDEX_PATH=%q QMD_CONFIG_DIR=%q qmd --index %q collection remove %q' "$INDEX_PATH" "$QMD_CONFIG_DIR" "$NAME" "$NAME"
    echo "WARN: collection '$NAME' still uses mask '$CUR', not '$MASK'. To switch, run this, then re-run init.sh: $RM_CMD" >&2
  fi
fi
qmd --index "$NAME" update
qmd --index "$NAME" embed

echo
echo "qmd project '$NAME' ready in: $DIR"
echo "Shipped the 'qmd-ask' skill to .claude/skills/qmd-ask/ — ask questions about this folder to use it."
qmd --index "$NAME" status 2>/dev/null || true
