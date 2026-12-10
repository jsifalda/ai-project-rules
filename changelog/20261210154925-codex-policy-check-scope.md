# Check the Codex policy key only under policy:

- The Codex sync now accepts `allow_implicit_invocation: false` only as a direct child of a top-level `policy:` key in `agents/openai.yaml`.
- A missing `openai.yaml` and a file with no such line now get separate warnings.
- Why: Codex ignores a flat key, so the old check stayed silent on a skill that Codex can still invoke. The old warning also said the file was missing when it was present.
