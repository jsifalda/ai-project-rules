# Add unslop-codebase skill

- Added `unslop-codebase`: a read-only audit of a whole repo or folder for the junk code, tests and comments that LLMs add.
- Subagents read every source and test file against a bundled catalog. A second agent then tries to prove that each flagged piece is needed.
- Why the second agent: code that looks unused is often loaded from config, an entry point or by name, so one opinion is not enough to delete it.
- Why scripts do the file list, the receipt checks and the line totals: a model skips files and counts overlapping findings twice.
