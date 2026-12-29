# instructions

Jiri's personal monorepo of AI-tool instructions: rules, skills, and slash commands consumed by Claude Code, Copilot CLI, Gemini CLI, Cursor, and any other agent that can read markdown.

Everything here is tool-agnostic where possible. Each AI tool picks up what it needs through its own loading mechanism (Claude Code via the sync hook, Cursor via `@file` references, Gemini CLI via its commands directory, etc.).

## Repository layout

| Path | Purpose |
| --- | --- |
| `rules/` | Rule files — the always-loaded core (principles, blockers, restrictions, secrets, verification gate) and on-demand rules for coding, testing, git, docs, authoring and stack choice |
| `skills/` | Agent skills following the [agentskills.io](https://agentskills.io/specification) spec. Each subdir has a `SKILL.md` |
| `agents/` | Custom subagent definitions (`worker`, `scout`), linked into `${CLAUDE_CONFIG_DIR:-~/.claude}/agents/` by the sync hook |
| `archive/` | Retired instructions, kept for reference. The sync hook reads only `skills/` and `agents/`, so nothing in `archive/` loads. `archive/skills/<name>/` holds a retired skill |
| `gemini-cli/commands/` | `.toml` slash commands for Gemini CLI (`description` + `prompt` with `{{args}}`) |
| `create-prd.md`, `generate-tasks.md`, `process-task-list.md`, `feature-request.md` | Standalone PRD workflow prompts (the original "AI Dev Tasks" pipeline) |
| `CLAUDE.md` / `AGENTS.md` | Project instructions for AI tools. `AGENTS.md` is a symlink to `CLAUDE.md` |
| `changelog/` | One entry file per agent session, `YYYYMMDDHHMMSS-short-slug.md` |
| `changelog.md` | **Frozen archive** of pre-`changelog/` entries — do not edit or append |
| `scripts/`, `.githooks/` | Universality scanner, hook installer, the tracked `pre-commit` hook, the upstream skill-sync scripts, and `synced-skills.txt` (see [Upstream skill sync](#upstream-skill-sync)) |
| `_prds/`, `_tasks/`, `_tickets/` | Generated outputs from the PRD workflow (gitignored) |

## How it gets into Claude Code & Copilot CLI

A `SessionStart` hook symlinks every `skills/*/` folder into `${CLAUDE_CONFIG_DIR:-~/.claude}/skills/`, so skills appear automatically inside Claude Code at every session start — no manual install step.

The canonical hook script lives in this repo at `skills/setup-skills-autorefresh/scripts/sync-skills.js`. It syncs whatever **source folders are passed to it as arguments** (and prunes symlinks for skills you've removed). Register it on a machine with the bundled `setup-skills-autorefresh` skill, which bakes the folders into the hook command in `${CLAUDE_CONFIG_DIR:-~/.claude}/settings.json`. The first source wins on a name conflict. A re-run rewrites the whole command, so pass every source each time. The `--codex` flag registers the same hook for Codex CLI in `${CODEX_HOME:-~/.codex}/hooks.json`. That target symlinks skills into `${CODEX_HOME:-~/.codex}/skills/` and writes `agents/*.md` as `agents/*.toml`.

```bash
bash skills/setup-skills-autorefresh/scripts/install.sh ~/instructions/skills
# several sources, first wins
bash skills/setup-skills-autorefresh/scripts/install.sh <private-skills-dir> ~/instructions/skills
# Codex CLI
bash skills/setup-skills-autorefresh/scripts/install.sh --codex <private-skills-dir> ~/instructions/skills
```

- **Copilot CLI** uses a parallel script at `~/.copilot/hooks/sync-skills.js` that copies (not symlinks, [github/copilot-cli#1021](https://github.com/github/copilot-cli/issues/1021)) skills into `~/.copilot/skills/`.

The hook script is the source of truth for the sync behaviour — read it directly if you need to debug.

## How it gets into Claude's chat surfaces

The symlink hook only reaches CLI tools that read the filesystem. To use these skills in Claude on iOS, Desktop, or the web, they have to be served over a remote MCP connector instead.

The companion `skills-mcp` server does that: it clones a repo laid out like this one, parses each `SKILL.md` frontmatter, and exposes **one MCP tool per skill** — the tool description is the skill's `description`, so Claude can pick a skill implicitly rather than you naming it. It polls the tracked branch, so a skill edited and pushed here reaches connected clients without any client-side step. It is read-only and serves nothing outside the skills tree.

You host it yourself — there is no shared instance. Point it at your own fork and connect it with your own domain and credentials.

### Running it on your own server

The shape of a working deployment, if you want to reproduce it:

- A small service speaking **MCP over Streamable HTTP**, bound to **loopback only** and never exposed directly. It keeps a clone of the skills repo on disk and re-reads it when the tracked branch moves.
- Configuration entirely through environment variables: the git URL and branch to track, a bearer token, the credentials for the login gate in front of the OAuth flow, and the `Host` / `Origin` allowlists the MCP transport enforces. Both allowlists must name the public hostname and the client's origin, or every MCP call is rejected (`421` / `403`) while the discovery endpoints keep answering normally — a failure that looks like a working server.
- A **TLS reverse proxy** in front. Leave the discovery and OAuth endpoints reachable, since clients need them to authenticate; the MCP and token endpoints can additionally be restricted to your client's egress range for defence in depth.
- Give the connector the **full endpoint URL, ending in `/mcp`**. With a bare origin, OAuth still completes and the client reports *connected* — then every MCP call `404`s and the tool list is silently empty.
- Keep it **read-only**: register no write tools, and resolve every requested file against the skill's own directory, rejecting `..`, absolute paths, and symlinks that escape the tree.

## Rules

The rule files under `rules/`. The `type` frontmatter is a convention for tools that honor it; in this setup a file loads only because `CLAUDE.md` names it.

- `rules/general.md` — always-loaded core: principles, blockers, restrictions, secrets handling, reading files, and the four-line verification gate that points to `rules/verification.md`. It opens with a trigger table routing to the on-demand rule files below.
- `rules/authoring.md` — how to write an instruction: directives with a short reason clause only when not self-evident, the always-loaded test, the token budget, and the ban on stating how many items a set holds. Loads when writing or editing an instruction file, a rule, or a `SKILL.md`.
- `rules/planning.md` — plan mode, re-planning, outage recovery, and design-from-an-established-product. Loads when planning a task with an architectural decision or a multi-file change, or an outage recovery.
- `rules/testing.md` — coverage, TDD, failure triage, concurrent test runs, and the ban on waiting real wall-clock in a test. Loads when writing, changing, running or triaging tests.
- `rules/coding.md` — coding standards, comment rules, TypeScript, and dependency management. Loads when writing, changing or reviewing code, a script or config, or adding, choosing or upgrading a dependency.
- `rules/git-ship.md` — destructive git and `glab` operations, diff and log ranges, commit message format, and MR/PR descriptions. Loads when committing, pushing, doing any PR or MR work, running a `glab` write, working in a git worktree, or making the first edit in a git repo (worktree entry).
- `rules/verification.md` — the verification phases: build, tests and lint, code review, and the end-to-end run with its `screenshots:` report line. Loads when changing code, config, a script, a skill, a rule, a prompt or a service, and before any done, fixed, shipped or works report.
- `rules/review-tiers.md` — the review tier (0, 1, 2) that sets how many review gates run, the one-line tier announcement, and the no-retry rule for CodeRabbit errors. Loads before any review or verification gate.
- `rules/docs-diagrams.md` — documentation and diagram rules. Loads when writing a doc, an ADR, a README, or a diagram.
- `rules/builder.md` — task-first guidance for picking an app stack (selection criteria plus a default-tools footnote), for new-app builds, plus the architecture rules for designing an interface or layer boundary.
- `rules/tailwind.md` — the Tailwind v4 preflight change that removed `cursor: pointer` from buttons, and the one `@layer base` fix that restores it.

`CLAUDE.md`'s First Action loads `rules/general.md` on every session, before anything else. Every other rule file is on demand: `general.md`'s trigger table names the condition that loads each one, so a session that never does that kind of work never pays for them. `rules/tailwind.md` is reached only from `rules/builder.md`, which names it under `## Related rules`. `rules/review-tiers.md` loads from the Verification Protocol's `When it fires` section in `CLAUDE.md`, not from that table. Frontend design thinking and aesthetics guidelines live in the `frontend-design` skill for general UI work, and the `hallmark` skill for anti-generic-AI-look builds, audits, redesigns, and design extraction from a URL or screenshot (see the Skills table).

## Skills

Each skill is a directory under `skills/` containing a `SKILL.md` with `name`, `description`, and `metadata.version` frontmatter (plus `metadata.upstream` for a skill vendored from another repo), followed by the skill body. See the [agentskills.io spec](https://agentskills.io/specification) for the format. The table below lists every skill in the repo — keep it in sync when you add, remove, or rename one. Each skill name links to its `SKILL.md`; new rows should link the name to `skills/<name>/SKILL.md` the same way.

The **Depends on** column lists other skills in this repo that the skill invokes or requires to function (`—` if none). It is mandatory: every row must declare its dependencies. A skill that only points the reader to another skill ("use X instead") or is synced from an upstream repo does not "depend on" it — leave the cell `—`.

The **Origin** column marks skills pulled from an upstream repo — link to that upstream repo's root (e.g. `mattpocock/skills`, `kepano/obsidian-skills`), or `—` for skills native to this repo. It is mandatory: every row must declare it.

The **`disable-model-invocation`** column shows `true` when the skill's `SKILL.md` frontmatter sets `disable-model-invocation: true`, so the skill runs only from its slash command and the model never auto-triggers it. Otherwise the cell is `—`. A skill marked restricted invocation in its `description` alone, such as `ship-pr`, has no flag and shows `—`. It is mandatory: every row must declare it.

| Skill | What it does | Depends on | Origin | `disable-model-invocation` |
| --- | --- | --- | --- | --- |
| [`audit-instructions`](skills/audit-instructions/SKILL.md) | Audit every instruction loaded in the current session's context and report all contradictions — inventories atomic rules, normalises each to a WHEN/DO/ON/UNLESS form, compares only overlapping triggers, and classifies each clash by type with verbatim evidence, severity, and paste-ready fix wording. Reports only, never rewrites. Slash-only. | — | — | `true` |
| [`better-plan`](skills/better-plan/SKILL.md) | Chained planning ritual: enhance the request via prompt-enhancer, build a plan (plan-mode rigor), stress-test it via grill-me (grill-with-docs instead for an ADR, a PRD, or a domain-model change), then cost-route each task via op with the session model as orchestrator (pass `--inline` to skip the routing); runs inside plan mode, so the routed plan lands in the plan file and goes through the native approval gate before it executes, then ships it as a PR via ship-pr once verification is green and nothing is left awaiting you. | `grill-me`, `grill-with-docs`, `op`, `prompt-enhancer`, `ship-pr` | — | — |
| [`better-task`](skills/better-task/SKILL.md) | Makes a task deeper, not bigger. Names the expert move you did not ask for, the rawest source, the methods and tools, and an outside check, then rewrites the prompt. | — | — | — |
| [`brainstorm`](skills/brainstorm/SKILL.md) | Restate the request sent with it and state its assumptions without a wait, then generate many distinct ideas through inversion, analogy and constraint lenses, replace the obvious ones, score and shortlist the top 3, critique them against the request and re-rank, then give one next step. | `rephrase` | — | — |
| [`brave-submit-site`](skills/brave-submit-site/SKILL.md) | Submit a site URL or bare domain to Brave Search for indexing or re-fetching via the public `search.brave.com/submit-url` form, driven with Playwright; confirms the Success state and explains how to verify indexing later. | — | — | `true` |
| [`claude-allow-home`](skills/claude-allow-home/SKILL.md) | Mark a folder as trusted in Claude Code (sets `hasTrustDialogAccepted`), skipping the interactive trust prompt. | — | — | `true` |
| [`code-review`](skills/code-review/SKILL.md) | Five-axis code review (correctness, readability, architecture, security, performance) of a diff, PR, or paths. Runs as a forked read-only Sonnet subagent and replaces the bundled `/code-review`. | — | [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) | — |
| [`code-review-nuclear`](skills/code-review-nuclear/SKILL.md) | Strict single-axis structural/architectural review of a diff or branch — hunts "code judo" moves that delete whole branches, layers, or abstractions, scored against Fowler smells and a fixed set of non-negotiable standards. Not a correctness, style, or security review. | — | [intercom/2x-skills](https://github.com/intercom/2x-skills) | — |
| [`council`](skills/council/SKILL.md) | Run a question or decision through a council of AI advisors that analyze, peer-review, and synthesize a verdict. | — | — | — |
| [`council-v2`](skills/council-v2/SKILL.md) | Run a decision through a routed council of reasoning modes and personas that analyze, peer-review, and synthesize a verdict. | `first-principles-mode`, `founder-thinking-mode`, `persona-stanier`, `persona-levelsio` | — | `true` |
| [`create-codebase-docs`](skills/create-codebase-docs/SKILL.md) | Generate an engaging `STARTHERE.md` codebase guide (architecture, decisions, Mermaid diagrams) and wire up auto-update checks. | — | — | — |
| [`create-product-vision`](skills/create-product-vision/SKILL.md) | Turn a short product or project description into one tight, motivating vision doc covering motivation, practical, and product angles, with the tagline offered in several wordings (motivational main, practical and product-descriptive alternatives). | `unslop` | — | — |
| [`create-role-prompt`](skills/create-role-prompt/SKILL.md) | Turn a role description into a paste-ready role charter prompt for an AI agent from a fixed template. Asks for missing context first. | — | — | — |
| [`create-skill`](skills/create-skill/SKILL.md) | Guide for authoring or updating a skill — SKILL.md structure, conventions, and validation. | — | — | — |
| [`create-svg-image`](skills/create-svg-image/SKILL.md) | Generate production-quality SVG images (banners, cards, OG images, badges) from a text description. | — | — | — |
| [`create-svg-logo`](skills/create-svg-logo/SKILL.md) | Create professional SVG logos from a description — multiple concepts, layout lockups, colour variations, and a usage-guidelines document. | — | — | — |
| [`distill-insight`](skills/distill-insight/SKILL.md) | Turn session failures into one reusable rule, or an edit to the rule that already covers it, flag any instruction it contradicts, and save it by scope to the project, shared, or memory target only after approval. | — | — | — |
| [`distill-notes`](skills/distill-notes/SKILL.md) | Distill raw notes into a sharp set of standalone maxims (drop 40-60% of ideas, compress to <=8 words, sharpen into antithesis/couplets); returns them in chat, then asks whether to also save to a .md file. | — | — | — |
| [`distill-notes-v2`](skills/distill-notes-v2/SKILL.md) | Process notes that mix facts with heuristics — organize the facts losslessly (grouped by category, deadlines flagged, every value verbatim) and distill the heuristics into sharpened maxims; returns both sections in chat, then asks whether to also save to a .md file. | — | — | — |
| [`distill-persona`](skills/distill-persona/SKILL.md) | Distill a leader's worldview from interview transcripts into a reusable advisor persona. | — | — | — |
| [`domain-modeling`](skills/domain-modeling/SKILL.md) | Build and sharpen a project's domain model — resolve terms into `GLOSSARY.md` and record ADRs as you design. | `setup-adrs` (optional) | [mattpocock/skills](https://github.com/mattpocock/skills) | — |
| [`dr`](skills/dr/SKILL.md) | Decision-grade research, verdict first, dated claims, primary sources, self-validated report. | `dra` | — | — |
| [`dra`](skills/dra/SKILL.md) | Frame the question first (the asker's goal, not only the literal wording), research the alternative angles, then reach a multi-source-verified answer, verdict first (YES, NO, or NOT A YES/NO QUESTION), with verification status, confidence, assumptions, and source footnotes. Validates its own answer with a stdlib script. | `dr` | — | — |
| [`find-skills`](skills/find-skills/SKILL.md) | Find a skill in the public skills.sh registry and clone an approved one into the current project — checks what you already have first, security-reviews every file before it lands, never installs anything globally. | — | [vercel-labs/skills](https://github.com/vercel-labs/skills) | — |
| [`first-principles-mode`](skills/first-principles-mode/SKILL.md) | Strip a problem back to fundamental truths and rebuild the answer from only what's verifiable. | — | — | — |
| [`founder-thinking-mode`](skills/founder-thinking-mode/SKILL.md) | Answer in a blunt founder-operator voice — the specific decision, the trade-off, and the real risk. | — | — | — |
| [`frontend-design`](skills/frontend-design/SKILL.md) | Create distinctive, production-grade frontend UI that avoids generic AI aesthetics. | — | — | — |
| [`generate-prd-tasks`](skills/generate-prd-tasks/SKILL.md) | Turn a PRD into a step-by-step developer task list (parent tasks + sub-tasks). | — | — | — |
| [`generate-user-scenarios`](skills/generate-user-scenarios/SKILL.md) | Derive BDD (Given/When/Then) user scenarios from a PRD or any problem-and-solution source and write them into that PRD as a `## User Scenarios` section, one per user story, edge case and failure path, every functional requirement covered. Reads, never edits, the scenario inventory. | — | — | — |
| [`goal-breakdown`](skills/goal-breakdown/SKILL.md) | Break a big finite goal into a sharp end state, ordered milestones (riskiest first), and one-day tasks with a single clear next action; re-plans as milestones complete. | — | — | `true` |
| [`grill-me`](skills/grill-me/SKILL.md) | Interview the user relentlessly about a plan, design, or decision until reaching shared understanding, working the design tree in rounds and asking every unblocked question in each round. | — | [mattpocock/skills](https://github.com/mattpocock/skills) | — |
| [`grill-with-docs`](skills/grill-with-docs/SKILL.md) | Run a `grill-me` interview that also builds domain-model docs — ADRs and glossary — as it goes. | `grill-me`, `domain-modeling` | [mattpocock/skills](https://github.com/mattpocock/skills) | — |
| [`hallmark`](skills/hallmark/SKILL.md) | Build a new page, or audit, redesign, or extract the design DNA of an existing page or screenshot, using a named theme catalog to avoid generic AI-generated aesthetics. | — | [Nutlope/hallmark](https://github.com/Nutlope/hallmark) | — |
| [`handoff`](skills/handoff/SKILL.md) | Compact the current conversation into a handoff document for another agent to pick up. | — | [mattpocock/skills](https://github.com/mattpocock/skills) | `true` |
| [`highlight-key-takeaways`](skills/highlight-key-takeaways/SKILL.md) | Highlight the key takeaways in an Obsidian note with `==highlight==` syntax, in place. | — | — | — |
| [`how`](skills/how/SKILL.md) | Explains how a subsystem works, a code walkthrough before a change, or where code should live, via read-only explorer and explainer subagents. | — | [cursor/plugins](https://github.com/cursor/plugins) | — |
| [`i-have-adhd`](skills/i-have-adhd/SKILL.md) | Reshape every response for an ADHD reader — action first, numbered steps, restated state, concrete time estimates, no preamble or closers. Invoked bare mid-session with work in flight, it opens by catching you up on where the work stands. Manual-invoke only. | — | [ayghri/i-have-adhd](https://github.com/ayghri/i-have-adhd) | `true` |
| [`implement-mcp-api`](skills/implement-mcp-api/SKILL.md) | Plan a remote MCP API for an existing application in plan mode, then implement it after approval. | — | — | — |
| [`improve-aiengineering`](skills/improve-aiengineering/SKILL.md) | Audit a repo so coding agents ship reliably. Applies the inverted pyramid of constraints, runs file-cited audit sections, most of them in read-only subagents, then reports up to 5 tasks by leverage against effort. The audit is read-only and reports in chat. Slash-only. | — | — | `true` |
| [`improve-project-workflows`](skills/improve-project-workflows/SKILL.md) | Analyze a repo for custom skill opportunities from git hotspots, change coupling, fix and revert commits, review comments and four read-only subagents, then report a ranked plan of the top 3 to 5 skill candidates. Writes no skill or file. | — | — | — |
| [`indie-hacker-wrapup`](skills/indie-hacker-wrapup/SKILL.md) | End-of-session ritual that mines the session across lenses (the product built, the craft behind it, and the stance taken), scores angles against a resonance bar, and drafts the strongest build-in-public post (or declines when nothing clears it), tracking past angles to repeat one only on stronger evidence. | `unslop` | — | — |
| [`investigate`](skills/investigate/SKILL.md) | Manual-invoke only. Read-only investigation mode. Changes nothing, verifies each finding end to end with a command, and reports the answer first with evidence. | — | — | `true` |
| [`landing-page-copy`](skills/landing-page-copy/SKILL.md) | Write a landing page from a product description, or improve an existing one (paste, file, or URL) — both driven by a scored loop over a conversion blueprint that rewrites what fails and re-scores until it converges. | `create-product-vision` | — | — |
| [`landing-page-viral-grill`](skills/landing-page-viral-grill/SKILL.md) | Audit a landing page against a viral checklist file, one verdict per check, then grill the gaps and plan the fixes. | `grill-me` | — | — |
| [`learn-taste`](skills/learn-taste/SKILL.md) | Turns every correction the user made in a session into a rule with its why, or a check, and writes the approved ones by scope to `DESIGN.md`, the project `CLAUDE.md`, the global rules, or memory. | — | [emilkowalski/skills](https://github.com/emilkowalski/skills) | — |
| [`loop-todos`](skills/loop-todos/SKILL.md) | Manual `/loop-todos` only — starts a self-cancelling recurring loop that claims one open backlog entry per firing, writes a plan for it, implements that plan, verifies it against the host project's own gates, closes it, updates stale docs, and opens one stacked pull request per entry. | `loop`, `setup-todo-backlog`, `ship-pr` | — | `true` |
| [`log-papercut`](skills/log-papercut/SKILL.md) | File a short papercut report when a skill, tool, CLI or doc gives friction, as a GitHub issue or a local JSONL line, then carry on with the task. | — | — | — |
| [`markdown`](skills/markdown/SKILL.md) | Create, refine, or convert content into strictly formatted, export-ready Markdown. | — | — | — |
| [`merge`](skills/merge/SKILL.md) | `/merge`, or merge main into this branch — fetch the remote default branch, merge it into the current branch (never rebase), resolve conflicts, run the project's own gates, push only the current branch to its own PR/MR. Worktree-safe, GitHub and GitLab, no provider CLI. | — | — | — |
| [`microsoft-clarity`](skills/microsoft-clarity/SKILL.md) | Add Microsoft Clarity analytics (heatmaps, session recordings) to a Next.js app. | — | — | — |
| [`nextjs-ga-tracking`](skills/nextjs-ga-tracking/SKILL.md) | Add GA4 tracking with GDPR-compliant Silktide cookie consent to a Next.js project. | — | — | — |
| [`obsidian-task-extractor`](skills/obsidian-task-extractor/SKILL.md) | Extract atomic tasks from a note and add them to `To Remember.md`. | — | — | — |
| [`op`](skills/op/SKILL.md) | Route each task in a plan to the cheapest capable Claude model (Haiku for chores, Sonnet by default, Opus for deep reasoning), then execute by dispatching tasks as subagents on their assigned model while the session model only orchestrates. | — | — | — |
| [`parallel-lanes`](skills/parallel-lanes/SKILL.md) | Turn a spec or PRD into a validated plan of file-disjoint lanes and batches for coding agents that run in parallel, without running them. | — | — | — |
| [`pdf`](skills/pdf/SKILL.md) | PDF toolkit — extract text/tables, create, merge/split, and fill forms at scale. | — | — | — |
| [`pdf-to-md`](skills/pdf-to-md/SKILL.md) | Convert a text-based PDF into one clean, structured Markdown file — layout-aware extraction, auto-strips page furniture, reflows paragraphs, maps structure to headings. | — | — | — |
| [`persona-levelsio`](skills/persona-levelsio/SKILL.md) | Channel Pieter Levels (levelsio) as a solo bootstrapped indie-hacker advisor, grounded in his frameworks and build-in-public voice. | — | — | — |
| [`persona-luca`](skills/persona-luca/SKILL.md) | Channel Luca Rossi (Refactoring newsletter) as an engineering-leadership advisor, grounded in his articles and named mental models. | — | — | — |
| [`persona-stanier`](skills/persona-stanier/SKILL.md) | Channel James Stanier as an engineering-leadership advisor, grounded in his blog posts and frameworks. | — | — | — |
| [`prd-creator`](skills/prd-creator/SKILL.md) | Generate lean, scannable PRDs in Markdown via a clarifying-questions interview. | `grill-me` (optional) | — | — |
| [`prompt-enhancer`](skills/prompt-enhancer/SKILL.md) | Transform a simple prompt into a high-quality, structured one for better AI results. | — | — | — |
| [`prototype`](skills/prototype/SKILL.md) | Build a throwaway prototype to flesh out a design, as a runnable terminal app or several toggleable UI variations. | — | [mattpocock/skills](https://github.com/mattpocock/skills) | `true` |
| [`qmd-project`](skills/qmd-project/SKILL.md) | Turn any folder into a folder-local qmd semantic index over its nested `.md` files (isolated from the global index, shared models) and ship a project-local `qmd-ask` skill that answers questions from it. | — | — | `true` |
| [`reddit-post`](skills/reddit-post/SKILL.md) | Create high-engagement Reddit posts (title + body) from a guided questionnaire. | — | — | — |
| [`rephrase`](skills/rephrase/SKILL.md) | Restates the user's goals and problem in your own words as a finished answer, with no confirmation question, and lists any assumptions it made. | — | [cursor/plugins](https://github.com/cursor/plugins) | — |
| [`rewrite`](skills/rewrite/SKILL.md) | Improve, correct, or rephrase text in its own language (DeepL Write style) with Simple/Business/Academic/Casual styles and Enthusiastic/Friendly/Confident/Diplomatic tones. Improve mode loads the unslop ruleset first so default output reads human. | `unslop` | — | — |
| [`seo-keyword-generator`](skills/seo-keyword-generator/SKILL.md) | Generate a categorized SEO keyword strategy for a side project via a questionnaire. | — | — | — |
| [`setup-adrs`](skills/setup-adrs/SKILL.md) | Bootstrap an Architecture Decision Record (ADR) system in any project — ADR dir + template + seed record ADR, `ARCHITECTURE.md` recap, and an ADR policy injected into AGENTS.md/CLAUDE.md. | — | — | — |
| [`setup-aiengineering`](skills/setup-aiengineering/SKILL.md) | Bootstrap a repo's AI-engineering baseline — inject verification/git/file-org policy blocks (plus an opt-in PRD gate) into AGENTS.md/CLAUDE.md, delegate ADRs/changelog/user-scenarios/TODO-backlog to their setup skills, and scaffold a worktree bootstrap hook plus a detected `.worktreeinclude`, with a Worktree Gate that starts every plan in a Claude Code worktree. For UI repos, writes a `DESIGN.md` source of truth for how the app looks (backfilled from existing UI code, or authored with the user), plus a rule block and a Design-in-sync gate that keep it enforced and current. Keeps that agent file to directives and read-first pointers only — documentation goes to README.md/ARCHITECTURE.md/`docs/adr/`, and a re-run offers to relocate any that drifted back in. Versioned and re-runnable — a coverage self-audit reports uncovered baseline concerns, and re-runs upgrade older setups to the current version. Detects pre-commit hooks, so a gate the hook already runs is not repeated by hand. Stack-agnostic. | `setup-adrs`, `setup-changelog`, `setup-user-scenarios`, `setup-todo-backlog`, `find-skills` (optional), `code-review-nuclear` (optional), `frontend-design` (optional), `hallmark` (optional) | — | `true` |
| [`setup-analytics`](skills/setup-analytics/SKILL.md) | Provision a Microsoft Clarity project and a GA4 property in your logged-in browser (Chrome, Brave or another Chromium browser with the Claude in Chrome extension), then install both tags in the current project. | `microsoft-clarity`, `nextjs-ga-tracking` | — | — |
| [`setup-changelog`](skills/setup-changelog/SKILL.md) | Bootstrap a per-session changelog system in any project (creates `changelog/`, adds the policy to AGENTS.md/CLAUDE.md). | — | — | — |
| [`setup-notifications`](skills/setup-notifications/SKILL.md) | Set up Claude Code push notifications via a webhook (e.g. n8n), so you get pinged when Claude needs your input or goes idle, optionally also at the end of every turn. | — | — | — |
| [`setup-rtk`](skills/setup-rtk/SKILL.md) | Install RTK (Rust Token Killer) on a machine for a single Claude Code profile — binary (Homebrew or official install script) + the `rtk hook claude` PreToolUse hook in settings.json, via RTK's own `rtk init`. | — | — | `true` |
| [`setup-skills-autorefresh`](skills/setup-skills-autorefresh/SKILL.md) | Install the SessionStart hook that auto-syncs skills from one or more chosen folders into Claude Code (`${CLAUDE_CONFIG_DIR:-~/.claude}/skills/`) or Codex CLI (`--codex`, `${CODEX_HOME:-~/.codex}/skills/`). | — | — | `true` |
| [`setup-todo-backlog`](skills/setup-todo-backlog/SKILL.md) | Bootstrap a known-issues backlog in any project — `docs/TODO.md` with dated immutable ids, optional checklist conversion, and a policy where entries are filed only on request and closed automatically on evidence. | — | — | — |
| [`setup-user-scenarios`](skills/setup-user-scenarios/SKILL.md) | Bootstrap a BDD user-scenarios inventory (`docs/user-scenarios.md`) + doc-sync policy in a project, then offer to seed scenarios into existing PRDs. | `generate-user-scenarios` (optional) | — | — |
| [`ship-pr`](skills/ship-pr/SKILL.md) | `/ship-pr`, the ship step of a skill that depends on it, or an instruction file that names it — go from a dirty working tree, or a committed branch, to an open PR/MR (self-assigned to you) in one pass, with a `## Verification` section that lists each check that ran and what stayed unverified, and any saved UI screenshots embedded in its description, then checks out the default branch again when the run started there. | — | — | — |
| [`ship-v1`](skills/ship-v1/SKILL.md) | Ship the smallest live version of a side project in one weekend, post it, then let real signal decide whether to continue, pivot, or drop. An anti-roadmap protocol for unvalidated, zero-user products. | — | — | — |
| [`statechart`](skills/statechart/SKILL.md) | Model a system that moves between states as a TLA+ spec, explore every reachable state, check each rule, draw a Mermaid statechart with the shortest path to each broken rule, and publish the chart and report as a page. Instructions only, no model checker needed. | — | [backnotprop/pstack](https://github.com/backnotprop/pstack) | `true` |
| [`summarise-text`](skills/summarise-text/SKILL.md) | Summarise pasted text, a local file, or an Obsidian note into main idea, takeaways, and an action plan. | — | — | — |
| [`summarise-url`](skills/summarise-url/SKILL.md) | Fetch a link's content and return a structured summary, plus a distilled set of maxims from the same content, in one reply. | `distill-notes` | — | — |
| [`translate-to-czech`](skills/translate-to-czech/SKILL.md) | Translate English text to Czech while preserving accuracy. | — | — | — |
| [`unslop`](skills/unslop/SKILL.md) | Drafts prose or edits existing text to cut AI tells against numbered pattern rules. | — | [cursor/plugins](https://github.com/cursor/plugins) | — |
| [`unslop-codebase`](skills/unslop-codebase/SKILL.md) | Audits a whole repo or folder for AI slop with parallel subagents: every source and test file is read in full, a second agent defends each finding, and a script counts each line once. Reports what can go, the risk and the real bugs. Changes no code. | — | — | — |
| [`verify-user-scenarios`](skills/verify-user-scenarios/SKILL.md) | Drive a project's documented user scenarios through a real browser with Playwright MCP and report what actually broke — selects browser-reachable scenarios, writes a falsifiable test plan, drives each serially against a dev server it starts itself, and judges every one as pass, fail, gap, drift or blocked with a screenshot as evidence. Reports only, never auto-fixes and never files a backlog entry. Slash-only. | — | — | `true` |
| [`why`](skills/why/SKILL.md) | Investigates why code is the way it is. Plans the evidence each question needs, picks the best present tool per need (git, PRs, MCPs, CLIs, web), queries them in parallel, then returns a cited, confidence-tiered answer. | — | [cursor/plugins](https://github.com/cursor/plugins) | — |
| [`yt-narrate-video`](skills/yt-narrate-video/SKILL.md) | Turn any YouTube link into an interactive narrated web page in an editorial New Yorker or NYT-graphics style, with a chapter-by-chapter retelling and timestamp links, genre-lens takeaways, original inline SVG illustrations, data-viz figures, fact-check boxes, and a filterable deck of takeaways. | — | — | — |
| [`yt-video-finder`](skills/yt-video-finder/SKILL.md) | Drive a real Chrome browser via Playwright to search YouTube, shortlist and rate candidates by engagement + comments, then pick the single best video for the user's criteria and write it up. | — | — | — |

_(Inside Claude Code you may also see skills loaded from other sources; this table covers the skills defined in this repo — `ls skills/`.)_

## Archive

Retired skills, kept for reference. The sync hook does not link them. CLAUDE.md under Conventions has the archive steps. The columns are the same as in the Skills table.

| Skill | What it does | Depends on | Origin | `disable-model-invocation` |
| --- | --- | --- | --- | --- |
| [`apple-mail-query`](archive/skills/apple-mail-query/SKILL.md) | Query the local Apple Mail (Mail.app) SQLite DB on macOS to list, search, count, or extract emails (read-only snapshot). | — | — | — |
| [`apple-mail-thread-export`](archive/skills/apple-mail-thread-export/SKILL.md) | Export Apple Mail conversation threads from a sender into one markdown file per thread, with an incremental manifest so re-runs only write new or changed threads. | — | — | — |
| [`create-implementation-plan`](archive/skills/create-implementation-plan/SKILL.md) | Generate a concise, machine-friendly implementation-plan template for engineering work. | — | — | `true` |
| [`defuddle`](archive/skills/defuddle/SKILL.md) | Extract clean markdown from web pages with the Defuddle CLI (strips clutter) to save tokens. Replaced by the `obsidian` plugin (`obsidian:defuddle`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`json-canvas`](archive/skills/json-canvas/SKILL.md) | Create and edit JSON Canvas (`.canvas`) files — nodes, edges, groups, connections. Replaced by the `obsidian` plugin (`obsidian:json-canvas`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`obsidian-bases`](archive/skills/obsidian-bases/SKILL.md) | Create and edit Obsidian Bases (`.base`) — table, card, list, map and kanban views, filters, formulas, summaries. Replaced by the `obsidian` plugin (`obsidian:obsidian-bases`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`obsidian-cli`](archive/skills/obsidian-cli/SKILL.md) | Interact with Obsidian vaults via the Obsidian CLI (read/create/search notes; plugin/theme dev + debug). Replaced by the `obsidian` plugin (`obsidian:obsidian-cli`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`obsidian-headless`](archive/skills/obsidian-headless/SKILL.md) | Sync and publish Obsidian vaults from the command line with Obsidian Headless (`ob`), without the desktop app. Replaced by the `obsidian` plugin (`obsidian:obsidian-headless`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`obsidian-markdown`](archive/skills/obsidian-markdown/SKILL.md) | Create and edit Obsidian Flavored Markdown (wikilinks, embeds, callouts, properties). Replaced by the `obsidian` plugin (`obsidian:obsidian-markdown`). | — | [kepano/obsidian-skills](https://github.com/kepano/obsidian-skills) | — |
| [`radical-feedback`](archive/skills/radical-feedback/SKILL.md) | Diagnose and improve feedback with Kim Scott's Radical Candor framework, or generate well-structured feedback for a situation. Merged into em-feedback. | — | — | — |
| [`retro`](archive/skills/retro/SKILL.md) | Look back over a coding session and propose fixes to the agent's environment: checks, pointers and standards. | — | [mattpocock/skills](https://github.com/mattpocock/skills) | `true` |
| [`write-like-human`](archive/skills/write-like-human/SKILL.md) | Apply a strict style guide so prose reads as human, not AI-generated. Merged into unslop. | — | — | — |

## Upstream skill sync

Some skills in the table above started life in someone else's repo. One script per upstream pulls them in. They are run by hand from the command line, not through an agent, because the work they do (fetch a tree, diff it against a baseline, write files) is fully deterministic and needs no judgment call. Each one flattens the upstream's nested layout (skills grouped under a plugin, category, or vendor directory) into this repo's flat `skills/<name>/`.

### `scripts/sync-anthropic-skills.sh`

Pulls from `anthropics/knowledge-work-plugins`, upstream a plugin marketplace where each skill lives nested under a plugin directory (`marketing`, `engineering`, and so on) or under `partner-built/<vendor>/`.

Flags:
- `<name> ...`: one or more skill names to sync
- `--list`, `-l`: print the full upstream catalog grouped by plugin, then exit
- `--dest <dir>`: sync into `<dir>` instead of this repo's `skills/` (also `--dest=<dir>`)
- `--help`, `-h`: show usage and exit

Run with no names and it re-syncs the previously-synced set recorded in its state file, erroring if that set is empty. A name that exists in more than one plugin needs qualifying as `<plugin>/<name>`. Set `GITHUB_TOKEN` to raise the GitHub API rate limit.

```bash
bash scripts/sync-anthropic-skills.sh --list
bash scripts/sync-anthropic-skills.sh standup incident-response
bash scripts/sync-anthropic-skills.sh marketing/standup
```

Before writing a staged skill, this script also runs `scripts/sync-anthropic-contextualize.py` over it: the helper strips links pointing at files that don't exist in this repo and marks unwired connector placeholders. One limitation worth knowing: upstream skills sometimes assume MCP connectors configured at the plugin level, and flattening leaves those behind, so a synced skill that needs external data may need its connector wired up separately.

### `scripts/sync-mattpocock-skills.sh`

Pulls from `mattpocock/skills`, upstream nesting every skill under a category directory (`engineering`, `productivity`, `misc`, `deprecated`, `in-progress`).

Flags:
- `--list`, `-l`: print the upstream catalog grouped by category, then exit
- `--dest <dir>`: sync into `<dir>` instead of this repo's `skills/` (also `--dest=<dir>`)
- `--help`, `-h`: show usage and exit

This repo carries these upstream skills. `prototype` (engineering) and `handoff` (productivity) came in through this script, and upstream has changed since. `grill-me`, `grill-with-docs` and `domain-modeling` are hand-ports with local edits. No baseline is committed for any of them, and the script refuses an existing skill that has no baseline entries, so a re-sync of a skill listed here is refused. Port an upstream change by hand: copy the new upstream body into the local `SKILL.md` and keep the existing frontmatter.

```bash
bash scripts/sync-mattpocock-skills.sh --list
bash scripts/sync-mattpocock-skills.sh <name>
bash scripts/sync-mattpocock-skills.sh <category>/<name>
```

These names are refused outright, exit code 2: `grilling` and `grill-me`. This repo carries the upstream `grilling` skill's body as `skills/grill-me/SKILL.md`, a deliberate fork with a different name. Syncing `grilling` under its own name would add a duplicate directory instead of refreshing the fork. Syncing upstream's own `grill-me` is worse: that name is a stub upstream, and it would overwrite the working fork with a skill that does nothing here. Both `better-plan` and `prd-creator` depend on the `grill-me` name, so this matters beyond the one skill. Pull an upstream change to it by hand instead: copy the upstream body into `skills/grill-me/SKILL.md` and keep the existing frontmatter.

### Overwrite safety and registering new skills

The sync scripts record every file they write in a sha256 baseline. The first sync to the default destination writes the baseline to `scripts/sync-baselines/anthropic.txt` or `scripts/sync-baselines/mattpocock.txt`, one file per script. Commit that file, so the gate holds on every clone and worktree. A `--dest` run keeps its own baseline under `scripts/.sync-state/`, which is gitignored.

A skill is refused and never overwritten in any of these cases. A local file differs from its baseline hash. A local file has no baseline entry. A baseline file is missing on disk. The skill directory contains a symlink. The skill directory exists but has no baseline entries. A skill whose directory does not exist is new and syncs normally. No flag overrides the refusal. The other skills in the same run still sync. The script exits with code 1 when any download error happened, else with code 2 when it refused anything, else with code 0. To take an upstream update for a refused skill, port it by hand, or delete the skill directory and run the sync again.

The `## Skills` table above is maintained by hand, not generated, so a sync does not register its own output. Every sync script prints a `NEW SKILLS — REGISTER THESE` block naming what landed. After a sync, add a row for each one, linking its `Origin` cell to the upstream repo root, and add its name to `scripts/synced-skills.txt` so the pre-commit hook skips `--require-version` for it.

The baseline hashes `SKILL.md` without its frontmatter `metadata` block, so adding `metadata.version` and `metadata.upstream` is not a local edit. A re-sync that overwrites a skill drops that block. Re-add `metadata.upstream` and bump `metadata.version` after each re-sync.

## Gemini CLI commands

TOML slash commands under `gemini-cli/commands/`. Format:

```toml
description = "One-line description shown in /help"
prompt = """
Your prompt body. Use {{args}} where the user's input should be interpolated.
"""
```

Current commands: `create-prd`, `feature-request`, `generate-changelog`, `process-task-list`, `summarise`.

Gemini CLI reads from its own config path — symlink or copy this directory there to wire them up.

## PRD workflow (legacy)

The original PRD → tasks → process pipeline this repo started as. Still usable as standalone prompts when you want a structured feature-development flow with manual review gates.

1. `create-prd.md` — interview-driven PRD generation. Output: `_prds/prd-[feature-name].md`.
2. `generate-tasks.md` — break the PRD into parent tasks, then sub-tasks (with a confirmation gate between them). Output: `_tasks/tasks-[name].md`.
3. `process-task-list.md` — instructs the AI to work one sub-task at a time, waiting for approval, running tests, committing per parent task.
4. `feature-request.md` — alternative entry point: skip the PRD and go straight from a feature request to a task list.

Usage in Claude Code / Cursor: reference the file with `@create-prd.md` (or your tool's equivalent) and let it drive.

Video demo of the original workflow on [Claire Vo's "How I AI" podcast](https://www.youtube.com/watch?v=fD4ktSkNCw4).

## Contributing

Personal repo, but PRs welcome if something here is genuinely useful elsewhere. To add:

- A **skill**: create `skills/<name>/SKILL.md` following the agentskills.io spec. It will be picked up by the sync hook on next session start. Add a matching row to the [Skills](#skills) table above, linking the name to `skills/<name>/SKILL.md`, **and fill the `Depends on` cell** — list every other repo skill this one invokes or requires, or `—` if it is self-contained — and the `disable-model-invocation` cell, `true` when its frontmatter sets the flag, else `—`.
- A **rule**: add `rules/<name>.md`. Give it `type: "always_apply"` frontmatter only if it must load on every session; an on-demand rule carries no frontmatter and is reached from the trigger table in `rules/general.md`.
- A **Gemini command**: add `gemini-cli/commands/<name>.toml`. Add it to the Current commands list above.

**Universality requirement:** anything added here must be reusable by any reader — no personal data, secrets, employer names, internal URLs, or hardcoded identities. Full policy: the [`## Universality requirement`](CLAUDE.md#universality-requirement) section of `CLAUDE.md`. After cloning, activate the pre-commit scanner once: `bash scripts/install-hooks.sh`.

**Verification gate:** every change here runs the repo's verification gate before it is reported done — the universality scanner, the skill validator, then a CodeRabbit review and the `code-review` skill. Every finding is triaged for relevance first: a relevant finding is fixed whatever its severity, and the rest are rejected with a stated reason. A fix that would grow the change, and anything that would change what a rule requires, always asks first — whatever its severity. Full policy: the [`## Verification Protocol (MANDATORY)`](CLAUDE.md#verification-protocol-mandatory) section of `CLAUDE.md`.

Log notable changes as a new file in `changelog/`, named `YYYYMMDDHHMMSS-short-slug.md`. The root `changelog.md` is a frozen archive — never append to it.

