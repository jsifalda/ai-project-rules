# Require a cause for each failing test before a fix plan

- `rules/testing.md` now requires an agent to give each failing test its cause, and to state how many of the failures a planned fix clears.
- Why: an agent planned a fix for one cause as if it cleared a whole set of failures with mixed causes.
- The `rules/testing.md` trigger in `rules/general.md` now also names triaging tests, so failure triage loads the rule.
- `README.md` describes the new trigger.
- The `rules/docs-diagrams.md` trigger drops its articles, so the always-loaded layer does not grow.
