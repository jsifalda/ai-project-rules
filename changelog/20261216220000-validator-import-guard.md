# Skill validator uv fallback runs only on a direct run

- `quick_validate.py` now does the uv re-run and the install hint only when it runs as a script. An importer such as `package_skill.py` gets the normal ImportError again.
- Why: on a machine with uv and no PyYAML, the import replaced the packager with the validator, so packaging printed "valid" and wrote no file.
- Added a regression test that runs the packager with no PyYAML and checks that uv is not called.
