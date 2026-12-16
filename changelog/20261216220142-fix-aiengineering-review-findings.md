# Fix review findings on improve-aiengineering

- Quick-wins mode now runs only small shortlist tasks, then asks before medium or large ones. Why: "implement" must not start large unattended edits.
- Phase 1 keeps one churn command, so the agent does not run the noisy one too.
- setup-aiengineering Step 9c checks that `improve-aiengineering` is available, and Steps 9 and 9b now run before it. Why: follow the file's own availability rule and remove the order conflict.
