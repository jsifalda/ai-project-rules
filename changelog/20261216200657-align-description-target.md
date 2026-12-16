# Align the skill description target to 150-250 chars

- Set the `description` target in `rules/authoring.md` and the `create-skill` guide and template to 150-250 chars, 400 for a RESTRICTED-INVOCATION skill. `CLAUDE.md` now points to the rule. The 1024 hard limit stays.
- Made `quick_validate.py` warn above 250 chars, or 400 for a RESTRICTED-INVOCATION skill, in place of 500.
- Told authors to open a description with the job and main trigger, and to keep routing triggers in the description and detail in the body.
- Why: most active skills already meet this target, and the old "target 500" and "be comprehensive" lines would grow the listing again. `council`, `create-product-vision`, `learn-taste` and `parallel-lanes` still exceed it, so `quick_validate.py` warns on them.
