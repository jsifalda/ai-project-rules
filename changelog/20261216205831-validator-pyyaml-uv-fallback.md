# Skill validator falls back to uv when PyYAML is missing

- `quick_validate.py` now runs itself again under `uv run --with pyyaml` when the current Python has no PyYAML. With no uv, it stops with a clear install hint.
- Why: Homebrew Python is first on the Mac PATH and has no PyYAML, so the pre-commit hook and the verification gate failed. pip cannot install into Homebrew Python (PEP 668), and a fixed interpreter path works on one machine only.
- Added regression tests for the re-run, the loop guard and the install hint.
