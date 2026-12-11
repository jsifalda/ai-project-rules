---
name: setup-skills-autorefresh
disable-model-invocation: true
description: "Set up auto-refresh syncing of agent skills into Claude Code or Codex CLI. Registers a SessionStart hook (Claude settings.json, or Codex hooks.json with --codex) that symlinks skill folders from one or more sources into skills/ and prunes removed ones. Asks for the sources if none given. Use when the user says \"set up skills auto-refresh\", \"install the skills sync hook\", or runs /setup-skills-autorefresh. Do NOT use for unrelated settings.json changes or one-off manual skill copying."
metadata:
  version: "1.4"
---

## What this does

Registers a `SessionStart` hook that runs `sync-skills.js` (bundled in this skill's `scripts/`)
at the start of every session. It supports the targets below:

- **Claude Code** (default). The hook lives in `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json`.
  It symlinks each skill folder (`<name>/SKILL.md`) found under the **source folders
  you choose** into `${CLAUDE_CONFIG_DIR:-~/.claude}/skills/`, and prunes symlinks for skills that no longer
  exist. It also links `agents/*.md` (the folder next to each source) into `${CLAUDE_CONFIG_DIR:-~/.claude}/agents/`.
- **Codex CLI** (`--codex`). The hook lives in `${CODEX_HOME:-~/.codex}/hooks.json` and runs
  `sync-skills.js --target codex`. It symlinks the skill folders into `${CODEX_HOME:-~/.codex}/skills/`
  and writes each `agents/*.md` as `${CODEX_HOME:-~/.codex}/agents/<name>.toml`.

Result: drop a skill into a source folder and it auto-loads next session, on any
machine where you ran this once.

The source folders are parameters baked into the hook command, so the same script syncs
whatever folders you point it at.

## Prerequisite

- `node`, from PATH or from nvm (the hook is a Node script). The hook command falls back to `${NVM_DIR:-~/.nvm}/nvm.sh` when the agent's PATH has no `node`, as with an agent started outside an interactive shell.
- The folders you want to sync, each holding `<skill>/SKILL.md` subdirectories.

## Steps

1. **Determine the source folders.**
   - If the user named one or more folders, use them.
   - If not, ask which folders to sync from. Recommend this repo's own `skills/`
     directory as the default (resolve it from this skill's own location — it is
     `<this-skill>/..`). Accept any absolute path the user gives instead.
   - Ask which target the user wants: Claude Code, Codex CLI, or both.

2. **Install**. Run the bundled installer with the chosen folders (from this skill's
   directory). The first source wins on a name conflict:

   ```bash
   # Claude Code
   bash scripts/install.sh <private-skills-dir> <public-skills-dir>
   # Codex CLI
   bash scripts/install.sh --codex <private-skills-dir> <public-skills-dir>
   ```

   The installer **validates** every path before it writes anything. Each path must exist, be a
   directory, and contain at least one `<skill>/SKILL.md`. It **refuses invalid paths**. If it
   errors, ask the user for a corrected path and retry. On success it backs up the config file
   to `.bak`, registers the hook idempotently, and runs it once so symlinks exist immediately.
   - Claude Code: it edits `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json` and removes any stale
     pre-repo hook copy at `${CLAUDE_CONFIG_DIR:-~/.claude}/hooks/sync-skills.js`.
   - Codex CLI: it merges a `SessionStart` entry (timeout 15) into
     `${CODEX_HOME:-~/.codex}/hooks.json` and keeps your other hooks.

3. **Verify:**

   ```bash
   grep sync-skills "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"   # shows the registered command + your folders
   ls -la "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills/"                   # skill symlinks now present
   # Codex CLI
   grep sync-skills "${CODEX_HOME:-$HOME/.codex}/hooks.json"              # shows the registered command + your folders
   ls -la "${CODEX_HOME:-$HOME/.codex}/skills/"                           # skill symlinks now present
   ls "${CODEX_HOME:-$HOME/.codex}/agents/"                               # agent .toml files now present
   ```

   Then restart Claude Code or Codex CLI. The skills under your folders load automatically.
   Claude Code also shows the "Syncing skills..." status at session start.
   Codex CLI runs a new or changed hook only after you trust it. Open `/hooks` in Codex and
   trust the `sync-skills.js` entry. Do this again after each re-run that changes the hook command, such as a new source list or an installer update.

## Notes

- **Idempotent / re-point**. A re-run rewrites the whole hook command, so pass **every**
  source folder on each run. A folder you leave out drops from the sync.
  Re-running with the same folders changes nothing. It never creates duplicate hook
  entries (it strips any prior `sync-skills.js` entry before adding the current one,
  which also migrates an older `~/.claude/hooks/sync-skills.js` registration).
- **Filtering** — to skip or restrict specific skills, edit the `WHITELIST` /
  `BLACKLIST` arrays at the top of `scripts/sync-skills.js`.
- **Timing** — Claude Code enumerates skills at session start, so a brand-new skill
  first appears in the *next* session. The installer's one-time run creates the symlink
  immediately, but enumeration still happens at startup.
- **Custom config dir** — with an absolute `CLAUDE_CONFIG_DIR`, the installer edits
  `<dir>/settings.json` and the hook links into `<dir>/skills/` and `<dir>/agents/`, instead of `~/.claude`. A
  relative value is ignored by the hook, which then uses `~/.claude`, while the installer
  still edits the relative path. Always pass an absolute path.
- **Scope**. This skill handles Claude Code and Codex CLI. A separate Copilot CLI variant
  (copy-based) is not handled here.
- **Codex agents**. Each `agents/*.md` becomes `<base>/agents/<name>.toml` with the first line
  `# managed-by: sync-skills`. Only files with that marker are rewritten or pruned. The sync sets
  `sandbox_mode = "read-only"` when the agent has a one-line `tools:` value with no Edit,
  MultiEdit, Write or NotebookEdit. Otherwise the agent inherits the session sandbox. An agent
  with no `description`, or whose `name`, `description` or `tools` is not a one-line value (a block scalar, a flow list or a block list), is skipped with a warning. A custom `worker.toml` replaces Codex's
  built-in `worker` role. The sync never touches `skills/.system/`. An absolute `CODEX_HOME` is
  required. A relative value makes the sync use `~/.codex` and print a warning, while the installer still edits the relative path.
- **Codex invocation policy**. Codex ignores `disable-model-invocation`. Add `<skill>/agents/openai.yaml`
  with `policy:` and `  allow_implicit_invocation: false` to keep a skill out of Codex's
  implicit invocation list. Explicit invocation still works. The Codex sync warns about each skill
  with `disable-model-invocation: true` and no such policy line in its own `<skill>/agents/openai.yaml`.
  A missing file and a file with no such line under `policy:` get separate warnings.
- **Rollback**. Restore `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json.bak` or
  `${CODEX_HOME:-~/.codex}/hooks.json.bak`, or delete the `sync-skills.js` entry from
  `hooks.SessionStart`.
