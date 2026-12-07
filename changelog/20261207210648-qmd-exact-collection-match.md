# qmd-project matches the collection name exactly

- `init.sh` and `ask.sh` now look for `(qmd://<name>/)` in `qmd collection list`, not a bare substring.
- Why: a name such as `qmd`, `add` or `one` matched the "No collections found" text, so a fresh clone never added its collection.
- The `init.sh` mask-drift warning now prints the remove command with `INDEX_PATH` and `QMD_CONFIG_DIR` set.
- Why: without them qmd reads the global config, so the printed command did not remove the folder collection.
