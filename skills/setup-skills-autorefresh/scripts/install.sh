#!/usr/bin/env bash
# install.sh — register the skills auto-sync hook for Claude Code or Codex CLI.
#
# Wires sync-skills.js (its sibling in this dir) in as a SessionStart hook, so every
# session start symlinks the skills under each <skills-source-dir> into the tool's
# skills/ folder. Claude Code: ${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json.
# Codex CLI (--codex): ${CODEX_HOME:-~/.codex}/hooks.json.
#
# Usage:
#   bash install.sh [--codex] <skills-source-dir> [<skills-source-dir> ...]
#   e.g. bash install.sh ~/instructions/skills
#        bash install.sh --codex ~/instructions/skills ~/more-skills
#
# Several dirs are in priority order: the first wins on a skill name conflict.
# --codex may appear anywhere in the args.
#
# Config location override (rare):
#   CLAUDE_CONFIG_DIR=/some/dir bash install.sh <dir>        # edits /some/dir/settings.json
#   CODEX_HOME=/some/dir bash install.sh --codex <dir>       # edits /some/dir/hooks.json
#
# Idempotent: re-running replaces any existing sync-skills hook entry (so it
# also migrates an older ~/.claude/hooks/sync-skills.js registration) and
# re-points it at the source dirs you pass. Requires: node.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd -P)"
HOOK="$SCRIPT_DIR/sync-skills.js"
REPO_SKILLS_DEFAULT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"   # this skill's own skills/ root

# 1. Split args into the --codex flag and the source dirs.
CODEX=0
SRC_ARGS=()
for arg in "$@"; do
  if [ "$arg" = "--codex" ]; then CODEX=1; else SRC_ARGS+=("$arg"); fi
done

if [ "${#SRC_ARGS[@]}" -lt 1 ]; then
  echo "usage: bash install.sh [--codex] <skills-source-dir> [<skills-source-dir> ...]" >&2
  echo "  the folders that hold your skill subdirs (<skill>/SKILL.md), first wins on a conflict" >&2
  echo "  suggested: $REPO_SKILLS_DEFAULT" >&2
  exit 2
fi

# node is required (the hook is a node script).
if ! command -v node >/dev/null 2>&1; then
  echo "error: node is required but not installed." >&2
  exit 1
fi

# The hook script must be present next to this installer.
if [ ! -f "$HOOK" ]; then
  echo "error: hook script not found: $HOOK" >&2
  exit 1
fi

# Every source must exist, be a directory and hold at least one syncable skill
# (<subdir>/SKILL.md). Resolve each to an absolute realpath. Validate all of
# them before any file is written.
ABS_SOURCES=()
for SRC_ARG in "${SRC_ARGS[@]}"; do
  if [ ! -d "$SRC_ARG" ]; then
    echo "error: not a directory: $SRC_ARG" >&2
    exit 1
  fi
  ABS_SOURCE="$(cd "$SRC_ARG" && pwd -P)"
  if ! ls -d "$ABS_SOURCE"/*/SKILL.md >/dev/null 2>&1; then
    echo "error: no skills found under $ABS_SOURCE (expected <skill>/SKILL.md)" >&2
    exit 1
  fi
  ABS_SOURCES+=("$ABS_SOURCE")
done

# 2. Locate the config file; ensure it exists; back it up.
if [ "$CODEX" -eq 1 ]; then
  CONFIG_DIR="${CODEX_HOME:-$HOME/.codex}"
  SETTINGS="$CONFIG_DIR/hooks.json"
  TARGET_FLAG="codex"; LABEL="hooks.json"
else
  CONFIG_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  SETTINGS="$CONFIG_DIR/settings.json"
  TARGET_FLAG=""; LABEL="settings"
fi
mkdir -p "$CONFIG_DIR"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak"

# 3. Soft warning: the running tool can rewrite its config on exit, or has not loaded the hook yet.
if [ "$CODEX" -eq 1 ]; then
  if pgrep -x codex >/dev/null 2>&1; then
    echo "warning: a 'codex' process is running — restart it so it picks up the hook." >&2
  fi
elif pgrep -x claude >/dev/null 2>&1; then
  echo "warning: a 'claude' process is running — restart it after this so the change isn't overwritten." >&2
fi

# Hooks run under /bin/sh with the launcher's PATH, which may lack an nvm-managed node.
# Load nvm only when node is not already on PATH and nvm.sh exists, so a host with no nvm
# still fails with a plain "node: not found". Export NVM_DIR first, because nvm.sh cannot
# find its own directory when dash sources it.
NODE_PREFIX='command -v node >/dev/null || { export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"; [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"; }; '

# 4. Idempotent merge: drop any existing sync-skills entry, add the current one.
#    Sources arrive as positional args, and node builds the command string.
HOOK="$HOOK" SETTINGS="$SETTINGS" TARGET_FLAG="$TARGET_FLAG" PREFIX="$NODE_PREFIX" node - "${ABS_SOURCES[@]}" <<'NODE'
const fs = require('fs');
const { HOOK, SETTINGS, TARGET_FLAG, PREFIX } = process.env;
const sources = process.argv.slice(2);

const raw = fs.readFileSync(SETTINGS, 'utf8').trim();
const cfg = raw ? JSON.parse(raw) : {};

cfg.hooks = cfg.hooks || {};
let sessionStart = Array.isArray(cfg.hooks.SessionStart) ? cfg.hooks.SessionStart : [];

// Drop any prior sync-skills.js entry across all groups (migrates old paths, dedupes).
for (const group of sessionStart) {
  if (group && Array.isArray(group.hooks)) {
    group.hooks = group.hooks.filter(
      (h) => !(h && typeof h.command === 'string' && h.command.includes('sync-skills.js'))
    );
  }
}

// Drop any group left empty so repeated re-installs don't accumulate orphan groups.
sessionStart = sessionStart.filter(
  (g) => !(g && Array.isArray(g.hooks) && g.hooks.length === 0)
);

// Ensure a group exists to hold the entry.
let group = sessionStart.find((g) => g && Array.isArray(g.hooks));
if (!group) { group = { hooks: [] }; sessionStart.push(group); }

const target = TARGET_FLAG ? ` --target ${TARGET_FLAG}` : '';
group.hooks.push({
  type: 'command',
  command: PREFIX + `node "${HOOK}"${target}` + sources.map((s) => ` "${s}"`).join(''),
  timeout: 15,
  statusMessage: 'Syncing skills...',
});

cfg.hooks.SessionStart = sessionStart;

const tmp = SETTINGS + '.tmp';
fs.writeFileSync(tmp, JSON.stringify(cfg, null, 2) + '\n');
try {
  fs.renameSync(tmp, SETTINGS);
} catch (e) {
  try { fs.unlinkSync(tmp); } catch {}
  throw e;
}
console.log('[install] registered SessionStart hook in ' + SETTINGS);
NODE

# 5. Run the hook once now so symlinks exist immediately (CODEX_HOME passes through the environment).
if [ "$CODEX" -eq 1 ]; then
  node "$HOOK" --target codex "${ABS_SOURCES[@]}"
else
  node "$HOOK" "${ABS_SOURCES[@]}"
fi

# 6. Claude only: remove the stale, pre-repo hook copy if present (registration
#    no longer points there; identical content lives in the repo, and
#    settings.json.bak rolls back the registration — so removal is safe and reversible).
if [ "$CODEX" -eq 0 ]; then
  LEGACY="$CONFIG_DIR/hooks/sync-skills.js"
  if [ -f "$LEGACY" ] && [ "$LEGACY" != "$HOOK" ]; then
    rm -f "$LEGACY"
    echo "[install] removed stale hook copy: $LEGACY"
  fi
fi

# 7. Report.
CMD="${NODE_PREFIX}node \"$HOOK\""
[ "$CODEX" -eq 1 ] && CMD="$CMD --target codex"
for s in "${ABS_SOURCES[@]}"; do CMD="$CMD \"$s\""; done
echo
echo "Done."
echo "  hook script : $HOOK"
echo "  syncing from: ${ABS_SOURCES[*]}"
echo "  $LABEL    : $SETTINGS  (backup: $SETTINGS.bak)"
echo "  command     : $CMD"
if [ "$CODEX" -eq 1 ]; then
  echo "Restart Codex, then trust the sync-skills.js hook in /hooks. Codex skips an untrusted hook."
else
  echo "Restart Claude Code so skill enumeration picks up the change."
fi
