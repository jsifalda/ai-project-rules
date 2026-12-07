# qmd-project rebuilds the index on demand

- Add `--mask <glob>` to `init.sh` so a project can index a subfolder or other file types.
- Ship `ask.sh` on every `init.sh` run, with the index name and mask baked in. The SessionStart hook now runs `ask.sh ensure`.
- Why: the index is per machine and `.qmd/` is gitignored, so a fresh clone had no index. Now any clone rebuilds it on demand.
- Bump `qmd-project` to 1.1.
