# Report template

Write the Phase 1 report in chat with this layout. Keep it short. Cite a file path, count, commit or command output for every finding. Mark a finding without evidence "unverified".

```markdown
## AI-engineering audit: <repo name>

Stack: <languages, frameworks, package manager>. CI: <system or none>. Inputs: <given by the user, or inferred from the repo>. History signal: <normal, or weak and why>.

### 1. Codebase as memory
- <finding> | evidence: <path:line, count, sha or command → output> | level: <pyramid level> | fix: <change>

### 2. Hands and eyes
- Blind surfaces: <surface> | evidence: <...> | missing feedback: <...>
- Verification path for <feature>: run <command>, go to <entry point>, capture <artifact>. Add: <driving CLI or feature map>.
- Evidence standard: <what counts as proof in this domain>.

### 3. Formal verification targets
- <candidate> | evidence: <path:line, fix commits> | layers: <property tests, model, proof> | properties: <...> | statechart: <where it helps>
- Skipped: <areas> | reason: <...>

### 4. Agent rules and skills
- <file:line> | problem: <stale, contradiction, broken reference or duplicate> | evidence: <...> | action: <delete, promote to level N, or keep>
- Ablation: <rule> | tasks: <...> | metric: <...> | delete when: <...>

### 5. Feedback loop
- Shape: <triage-to-evidence or narrow autonomous lane>, because <reason>.
- Steps: <step → artifact>, ...
- Meta-loop: <failure signal> → <where it lands> → <pyramid level it changes>.

### Shortlist (by leverage against effort)
1. <task> | level: <pyramid level> | effort: <small, medium or large> | proof before code changes: <exact artifact> | from: <section and finding>
2. ...

Unverified: <claims a section made that the main session could not confirm, or none>

Which slice do you want to start with?
```

- List up to 5 tasks in the shortlist, never more than 5. Fewer real tasks → list fewer. Never pad the list.
- For each task, state the proof artifact before any code changes.
- Replace the closing question with the line for the mode the user named:
  - `audit-only`: "Mode audit-only. The audit stops here."
  - `audit + propose plan, then wait`: the plan for the shortlist, then "Approve the plan to start Phase 2."
  - `audit + implement highest-leverage quick wins`: "Starting Phase 2 with the small tasks <task numbers>. I will ask before any medium or large task." No small task → "No small task in the shortlist. Which slice do you want to start with?"
