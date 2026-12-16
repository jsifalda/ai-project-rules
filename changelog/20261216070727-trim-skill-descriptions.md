# Trim skill descriptions to cut listing tokens

- Cut each active skill `description` to about 150 to 250 chars, RESTRICTED-INVOCATION skills to about 400, and bumped each edited skill one minor version.
- Kept the job clause, real trigger phrases, the slash command and one sibling pointer. Left the skills in `scripts/synced-skills.txt` unchanged, because a re-sync overwrites them.
- Why: every session loads the skill listing. It was too long, and Claude Code showed many skills with no description at all. A listing-only routing eval (2 triggers and 1 near-miss per skill) ran before and after, with no regression left.
