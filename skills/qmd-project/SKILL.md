---
name: qmd-project
disable-model-invocation: true
description: "Turn the current folder into a local on-device qmd knowledge base, a private semantic index over its nested .md files. Sets up a folder-scoped qmd MCP server, an auto-reindex-on-session-start hook and a folder CLAUDE.md. Use when the user says \"index this folder for qmd\", \"make this folder a qmd project\", \"set up local qmd search here\" or /qmd-project. Do NOT use to search an already-indexed folder (just query it) or to add a folder to the global qmd index."
metadata:
  version: "1.2"
---

# qmd-project

Bootstrap any folder of markdown into a queryable, folder-local qmd "project". After setup, questions about the folder's contents are answered from a local semantic index, not by reading files one by one.

## Isolation model (why this is safe)

qmd keeps three things in separate places:
- **Models** (2.1GB) at `~/.cache/qmd/models` -> kept global and shared, never duplicated.
- **Index DB** via `INDEX_PATH` -> written to `<folder>/.qmd/<NAME>.sqlite`.
- **Collections config** via `QMD_CONFIG_DIR` -> written to `<folder>/.qmd/config/<NAME>.yml`.

Both the DB and the config are scoped into the folder, plus a named index `<NAME>`. A bare `qmd` call from anywhere else reads the global config and DB and **cannot see this folder**. The data lives inside the folder and deletes with it.

## Steps

1. Determine the target folder. Default to `$PWD` (the folder Claude Code was opened in). If the user named a specific folder, use that.

2. Run the bundled bootstrap, passing the target folder:
   ```bash
   ~/.claude/skills/qmd-project/scripts/init.sh "$PWD" [--mask '<glob>']
   ```
   `--mask` sets which files qmd indexes. The default is `**/*.md`. It can go anywhere in the arguments. The folder stays the positional argument. Example: `--mask 'knowledge/**/*.md'`.

   It is idempotent. It writes `.mcp.json`, `.claude/settings.json` (pre-approves the MCP server + a SessionStart hook that runs `ask.sh ensure`), appends `/.qmd/` to `.gitignore`, ships a project-local `qmd-ask` skill into `.claude/skills/qmd-ask/` (baked with this index name), appends a qmd section to the folder `CLAUDE.md`, then runs `qmd collection add` + `update` + `embed`. The first `embed` loads the shared models and is the slow step. Re-runs are incremental.

3. Report the result: the index name, the doc/chunk counts from the `qmd status` output, and that the `qmd-ask` skill was shipped (the user asks questions about the folder to use it; it auto-loads on the next Claude Code start in the folder).

## After bootstrap

- **Query now (same session), via CLI:**
  ```bash
  INDEX_PATH=.qmd/<NAME>.sqlite QMD_CONFIG_DIR=.qmd/config qmd --index <NAME> query "<question>"
  ```
  Always set both env vars and the `--index` flag, or qmd hits the global index instead.
- **Next Claude Code start in this folder:** the `qmd` MCP `query` tool is live (MCP servers load at startup) and the SessionStart hook keeps the index fresh automatically. Tell the user to restart Claude Code once to get the MCP tool. No restart is needed to query via the CLI.

## New machine or fresh clone

- The index is per machine. `.qmd/` is gitignored, so a clone has no index.
- The tracked `ask.sh` holds the index name and the mask. Any clone can rebuild from it.
- At session start, `ask.sh ensure` refreshes a ready index in the background. A missing index gives a notice. Tell the user, then run `.claude/skills/qmd-ask/scripts/ask.sh build` on the first turn that needs the knowledge.
- `build` runs detached. It uses the lock `.qmd/build.lock` and writes the log `.qmd/build.log`.
- Every other `ask.sh` verb exits 1 while the index is not built. `init.sh` without `--mask` keeps the mask baked in the existing `ask.sh`.
- Re-running `init.sh` always ships `ask.sh` again, with the current name and mask. The `qmd-ask` `SKILL.md` is shipped only when it is missing.

## Maintenance

- Force a refresh after editing files: `~/.claude/skills/qmd-project/scripts/reindex.sh "$PWD"` (or the CLI env prefix above with `qmd --index <NAME> update && qmd --index <NAME> embed`).
- Remove the project: delete the folder's `.qmd/` dir and the `qmd` entries from `.mcp.json` / `.claude/settings.json`.

## Notes

- `NAME` is the sanitized folder basename (lowercase, spaces to dashes, kept to `a-z0-9._-`).
- Requires `qmd` and `jq` on PATH. Do not scope `XDG_CACHE_HOME` into the folder, that would re-download the 2.1GB models per project.
- Absolute paths are written into `.mcp.json`. If the folder will be committed to a public repo, switch them to relative (`.qmd/<NAME>.sqlite`, `.qmd/config`) to avoid leaking your home path.
