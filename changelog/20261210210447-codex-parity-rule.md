# Require Codex parity for new and edited skills

- `CLAUDE.md` now binds every new or edited skill and subagent to work in Codex CLI, and Step 1 runs the Codex sync into a temp folder as a gate.
- `create-skill` tells authors to add `agents/openai.yaml` when they set `disable-model-invocation`.
- Why: the sync hook links every skill into Codex too, so a skill that skips these steps breaks there with no error in Claude Code.
