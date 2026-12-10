---
name: create-skill
description: Guide for creating effective skills. This skill should be used when users want to create a new skill (or update an existing skill) that extends Claude's capabilities with specialized knowledge, workflows, or tool integrations. Do NOT use to write a rule file, a CLAUDE.md, or a slash command, or to run an existing skill.
license: Complete terms in LICENSE.txt
metadata:
  version: "1.7"
---

# Create Skill

This skill provides guidance for creating effective skills.

## About Skills

Skills are modular, self-contained packages that extend Claude's capabilities by providing
specialized knowledge, workflows, and tools. Think of them as "onboarding guides" for specific
domains or tasks—they transform Claude from a general-purpose agent into a specialized agent
equipped with procedural knowledge that no model can fully possess.

### What Skills Provide

1. Specialized workflows - Multi-step procedures for specific domains
2. Tool integrations - Instructions for working with specific file formats or APIs
3. Domain expertise - Company-specific knowledge, schemas, business logic
4. Bundled resources - Scripts, references, and assets for complex and repetitive tasks

### Types of Skills

Skills fall into distinct categories, and the distinction matters for how long they stay useful:

- **Capability skills** — teach Claude a procedure the base model can't do reliably (e.g., PDF form filling, OOXML editing). These may become unnecessary as models improve.
- **Preference skills** — encode team or project workflow (e.g., code-review checklist, commit-message format). These stay useful as long as the underlying process does, but must be kept in sync with how the team actually works.

## Core Principles

### Concise is Key

The context window is a public good. Skills share the context window with everything else Claude needs: system prompt, conversation history, other Skills' metadata, and the actual user request.

**Default assumption: Claude is already very smart.** Only add context Claude doesn't already have. Challenge each piece of information: "Does Claude really need this explanation?" and "Does this paragraph justify its token cost?"

Prefer concise examples over verbose explanations. For deeper guidance on phrasing instructions (directives, examples-first, explain-the-why, avoiding overfit), see [references/writing-style.md](references/writing-style.md).

### Referencing Other Skills (confirm first)

Skills should be self-contained. Before a skill's body names another skill (a passing note such as "see the X skill", a cross-link, or an instruction to invoke or delegate to it), ask the user to confirm that reference. Leave it out unless the user approves it.

This gate is per-reference: confirm each one, not once per skill.

**Why:** skill-to-skill references create hidden coupling. If the referenced skill is renamed, moved, or changed, the reference breaks silently and the consumer has no way to know. Keeping skills decoupled keeps them portable across tools (Claude Code, Copilot, Gemini).

Once the user confirms a reference that makes this skill invoke or require another skill, record it in the `Depends on` column of the README `## Skills` table (see the README "Contributing" / add-a-skill note) so the coupling is visible to anyone reading the repo.

### Set Appropriate Degrees of Freedom

Match the level of specificity to the task's fragility and variability:

**High freedom (text-based instructions)**: Use when multiple approaches are valid, decisions depend on context, or heuristics guide the approach.

**Medium freedom (pseudocode or scripts with parameters)**: Use when a preferred pattern exists, some variation is acceptable, or configuration affects behavior.

**Low freedom (specific scripts, few parameters)**: Use when operations are fragile and error-prone, consistency is critical, or a specific sequence must be followed.

Think of Claude as exploring a path: a narrow bridge with cliffs needs specific guardrails (low freedom), while an open field allows many routes (high freedom).

### Anatomy of a Skill

Every skill consists of a required SKILL.md file and optional bundled resources:

```
skill-name/
├── SKILL.md (required)
│   ├── YAML frontmatter metadata (required)
│   │   ├── name: (required)
│   │   └── description: (required)
│   └── Markdown instructions (required)
└── Bundled Resources (optional)
    ├── scripts/          - Executable code (Python/Bash/etc.)
    ├── references/       - Documentation intended to be loaded into context as needed
    └── assets/           - Files used in output (templates, icons, fonts, etc.)
```

#### SKILL.md (required)

Every SKILL.md consists of:

- **Frontmatter** (YAML): Contains `name` and `description` fields. These are the only fields that Claude reads to determine when the skill gets used, thus it is very important to be clear and comprehensive in describing what the skill is, and when it should be used.
- **Body** (Markdown): Instructions and guidance for using the skill. Only loaded AFTER the skill triggers (if at all).

#### Bundled Resources (optional)

##### Scripts (`scripts/`)

Executable code (Python/Bash/etc.) for tasks that require deterministic reliability or are repeatedly rewritten.

- **When to include**: When the same code is being rewritten repeatedly or deterministic reliability is needed
- **Example**: `scripts/rotate_pdf.py` for PDF rotation tasks
- **Benefits**: Token efficient, deterministic, may be executed without loading into context
- **Note**: Scripts may still need to be read by Claude for patching or environment-specific adjustments

##### References (`references/`)

Documentation and reference material intended to be loaded as needed into context to inform Claude's process and thinking.

- **When to include**: For documentation that Claude should reference while working
- **Examples**: `references/finance.md` for financial schemas, `references/mnda.md` for company NDA template, `references/policies.md` for company policies, `references/api_docs.md` for API specifications
- **Use cases**: Database schemas, API documentation, domain knowledge, company policies, detailed workflow guides
- **Benefits**: Keeps SKILL.md lean, loaded only when Claude determines it's needed
- **Best practice**: If files are large (>10k words), include grep search patterns in SKILL.md
- **Avoid duplication**: Information should live in either SKILL.md or references files, not both. Prefer references files for detailed information unless it's truly core to the skill—this keeps SKILL.md lean while making information discoverable without hogging the context window. Keep only essential procedural instructions and workflow guidance in SKILL.md; move detailed reference material, schemas, and examples to references files.

##### Assets (`assets/`)

Files not intended to be loaded into context, but rather used within the output Claude produces.

- **When to include**: When the skill needs files that will be used in the final output
- **Examples**: `assets/logo.png` for brand assets, `assets/slides.pptx` for PowerPoint templates, `assets/frontend-template/` for HTML/React boilerplate, `assets/font.ttf` for typography
- **Use cases**: Templates, images, icons, boilerplate code, fonts, sample documents that get copied or modified
- **Benefits**: Separates output resources from documentation, enables Claude to use files without loading them into context

#### What to Not Include in a Skill

A skill should only contain essential files that directly support its functionality. Do NOT create extraneous documentation or auxiliary files, including:

- README.md
- INSTALLATION_GUIDE.md
- QUICK_REFERENCE.md
- CHANGELOG.md
- etc.

The skill should only contain the information needed for an AI agent to do the job at hand. It should not contain auxiliary context about the process that went into creating it, setup and testing procedures, user-facing documentation, etc. Creating additional documentation files just adds clutter and confusion.

### Progressive Disclosure Design Principle

Skills use tiered loading to manage context efficiently:

1. **Metadata (name + description)** - Always in context (~100 words)
2. **SKILL.md body** - When skill triggers (<5k words)
3. **Bundled resources** - As needed by Claude (Unlimited because scripts can be executed without reading into context window)

#### Progressive Disclosure Patterns

Keep SKILL.md body to the essentials and under 500 lines to minimize context bloat. Split content into separate files when approaching this limit. When splitting out content into other files, it is very important to reference them from SKILL.md and describe clearly when to read them, to ensure the reader of the skill knows they exist and when to use them.

**Key principle:** When a skill supports multiple variations, frameworks, or options, keep only the core workflow and selection guidance in SKILL.md. Move variant-specific details (patterns, examples, configuration) into separate reference files.

**Pattern 1: High-level guide with references**

```markdown
# PDF Processing

## Quick start

Extract text with pdfplumber:
[code example]

## Advanced features

- **Form filling**: See [FORMS.md](FORMS.md) for complete guide
- **API reference**: See [REFERENCE.md](REFERENCE.md) for all methods
- **Examples**: See [EXAMPLES.md](EXAMPLES.md) for common patterns
```

Claude loads FORMS.md, REFERENCE.md, or EXAMPLES.md only when needed.

**Pattern 2: Domain-specific organization**

For Skills with multiple domains, organize content by domain to avoid loading irrelevant context:

```
bigquery-skill/
├── SKILL.md (overview and navigation)
└── reference/
    ├── finance.md (revenue, billing metrics)
    ├── sales.md (opportunities, pipeline)
    ├── product.md (API usage, features)
    └── marketing.md (campaigns, attribution)
```

When a user asks about sales metrics, Claude only reads sales.md.

Similarly, for skills supporting multiple frameworks or variants, organize by variant:

```
cloud-deploy/
├── SKILL.md (workflow + provider selection)
└── references/
    ├── aws.md (AWS deployment patterns)
    ├── gcp.md (GCP deployment patterns)
    └── azure.md (Azure deployment patterns)
```

When the user chooses AWS, Claude only reads aws.md.

**Pattern 3: Conditional details**

Show basic content, link to advanced content:

```markdown
# DOCX Processing

## Creating documents

Use docx-js for new documents. See [DOCX-JS.md](DOCX-JS.md).

## Editing documents

For simple edits, modify the XML directly.

**For tracked changes**: See [REDLINING.md](REDLINING.md)
**For OOXML details**: See [OOXML.md](OOXML.md)
```

Claude reads REDLINING.md or OOXML.md only when the user needs those features.

**Important guidelines:**

- **Avoid deeply nested references** - Keep references one level deep from SKILL.md. All reference files should link directly from SKILL.md.
- **Structure longer reference files** - For files longer than 100 lines, include a table of contents at the top with line-number hints (e.g., `- Form filling (L40-90)`) so Claude can see the full scope when previewing and jump directly with offset reads.

## Skill Creation Process

Skill creation involves these steps:

1. Understand the skill with concrete examples
2. Plan reusable skill contents (scripts, references, assets)
3. Initialize the skill (run init_skill.py)
4. Edit the skill (implement resources and write SKILL.md)
5. Package the skill when it ships as a file (run package_skill.py)
6. Iterate based on real usage

Use these steps as an outline. Keep the order only where a step needs the output of an earlier one: initialize before you edit, and validate before you package.

### Step 1: Understanding the Skill with Concrete Examples

Skip this step only when the skill's usage patterns are already clearly understood. It remains valuable even when working with an existing skill.

To create an effective skill, clearly understand concrete examples of how the skill will be used. This understanding can come from either direct user examples or generated examples that are validated with user feedback.

For example, when building an image-editor skill, relevant questions include:

- "What functionality should the image-editor skill support? Editing, rotating, anything else?"
- "Can you give some examples of how this skill would be used?"
- "I can imagine users asking for things like 'Remove the red-eye from this image' or 'Rotate this image'. Are there other ways you imagine this skill being used?"
- "What would a user say that should trigger this skill?"

Conclude this step when there is a clear sense of the functionality the skill should support.

### Step 2: Planning the Reusable Skill Contents

To turn concrete examples into an effective skill, analyze each example by:

1. Considering how to execute on the example from scratch
2. Identifying what scripts, references, and assets would be helpful when executing these workflows repeatedly

Example: When building a `pdf-editor` skill to handle queries like "Help me rotate this PDF," the analysis shows:

1. Rotating a PDF requires re-writing the same code each time
2. A `scripts/rotate_pdf.py` script would be helpful to store in the skill

Example: When designing a `frontend-webapp-builder` skill for queries like "Build me a todo app" or "Build me a dashboard to track my steps," the analysis shows:

1. Writing a frontend webapp requires the same boilerplate HTML/React each time
2. An `assets/hello-world/` template containing the boilerplate HTML/React project files would be helpful to store in the skill

Example: When building a `big-query` skill to handle queries like "How many users have logged in today?" the analysis shows:

1. Querying BigQuery requires re-discovering the table schemas and relationships each time
2. A `references/schema.md` file documenting the table schemas would be helpful to store in the skill

To establish the skill's contents, analyze each concrete example to create a list of the reusable resources to include: scripts, references, and assets.

### Step 3: Initializing the Skill

At this point, it is time to actually create the skill.

Skip this step only if the skill being developed already exists, and iteration or packaging is needed. In this case, continue to the next step.

When creating a new skill from scratch, always run the `init_skill.py` script. The script conveniently generates a new template skill directory that automatically includes everything a skill requires, making the skill creation process much more efficient and reliable.

Usage (script paths in Steps 3 and 5 are relative to this skill's directory):

```bash
scripts/init_skill.py <skill-name> --path <output-directory>
```

The script:

- Creates the skill directory at the specified path
- Generates a SKILL.md template with proper frontmatter and TODO placeholders
- Creates example resource directories: `scripts/`, `references/`, and `assets/`
- Adds example files in each directory that can be customized or deleted

After initialization, customize or remove the generated SKILL.md and example files as needed.

### Step 4: Edit the Skill

When editing the (newly-generated or existing) skill, remember that the skill is being created for another instance of Claude to use. Include information that would be beneficial and non-obvious to Claude. Consider what procedural knowledge, domain-specific details, or reusable assets would help another Claude instance execute these tasks more effectively.

#### Universality Pre-flight (MANDATORY)

Every skill, public or private, must not hardcode a repo name, repo list, project slug or person. Discover them at runtime. Repo-specific values belong in that repo's own config.

If you are authoring this skill inside a public or shared instruction repo, the skill MUST be **universal** — usable by any reader on any machine, with zero personal data, secrets, employer-specific names, internal URLs, or hardcoded identities. Read that repo's root `CLAUDE.md` (its `## Universality requirement` section, where one exists) before writing any content.

Common pitfalls to avoid while drafting:

- Absolute paths like `/Users/<name>/...` — use `~`, `${HOME}`, or `$(dirname "${0}")`-derived paths instead.
- Real names, emails, handles, Slack/Atlassian account IDs — replace with placeholders or runtime lookups.
- Employer / team / internal-project names — parametrise or drop entirely.
- Internal hostnames (`*.internal`, `*.corp`) and internal Confluence/Linear/Jira IDs — keep them out; reference env vars or ask the user at runtime.
- Hardcoded secrets, even fake-looking ones — always `$ENV_VAR`, never literals.
- Repo names, repo lists, project slugs. In a repo with the universality scanner, add your own repo names to its `scripts/universality-denylist.txt` so the scanner catches them.
- A bare `$<digit>` in a SKILL.md, in code or prose. Claude Code replaces it with a skill argument when the skill loads. Write `${1}` in shell code, or `\$1` for literal text. `quick_validate.py` rejects the bare form.

In a repo that ships `scripts/check-universality.sh`, run the scanner before you finish Step 4:

```bash
bash scripts/check-universality.sh skills/<your-skill>/
```

It must exit clean. The pre-commit hook will block you otherwise.

#### Learn Proven Design Patterns

Consult these helpful guides based on your skill's needs:

- **Multi-step processes**: See references/workflows.md for sequential workflows and conditional logic
- **Specific output formats or quality standards**: See references/output-patterns.md for template and example patterns

These files contain established best practices for effective skill design.

#### Start with Reusable Skill Contents

To begin implementation, start with the reusable resources identified above: `scripts/`, `references/`, and `assets/` files. Note that this step may require user input. For example, when implementing a `brand-guidelines` skill, the user may need to provide brand assets or templates to store in `assets/`, or documentation to store in `references/`.

Added scripts must be tested by actually running them to ensure there are no bugs and that the output matches what is expected. If there are many similar scripts, only a representative sample needs to be tested to ensure confidence that they all work while balancing time to completion.

Any example files and directories not needed for the skill should be deleted. The initialization script creates example files in `scripts/`, `references/`, and `assets/` to demonstrate structure, but most skills won't need all of them.

#### Update SKILL.md

**Writing Guidelines:** Always use imperative/infinitive form.

##### Frontmatter

Write the YAML frontmatter with `name`, `description`, and `metadata.version` (see `Required: metadata.version` below):

- `name`: The skill name
- `description`: This is the primary triggering mechanism for your skill, and helps Claude understand when to use the skill. The description is in context on every request, so tuning it is often the highest-leverage change you can make to a skill — expect bigger wins from description rewrites than from body rewrites.
  - Include both what the Skill does and specific triggers/contexts for when to use it.
  - Include all "when to use" information here - Not in the body. The body is only loaded after triggering, so "When to Use This Skill" sections in the body are not helpful to Claude.
  - **Describe when the skill should NOT fire.** A description like *"Use for any document task"* hijacks unrelated requests. Spell out what's out of scope: *"Use when working with PDF files. Do NOT use for general document editing, spreadsheets, or plain text files."* Negative triggers are as important as positive ones.
  - Example description for a `docx` skill: "Comprehensive document creation, editing, and analysis with support for tracked changes, comments, formatting preservation, and text extraction. Use when Claude needs to work with professional documents (.docx files) for (1) Creating new documents, (2) Modifying or editing content, (3) Working with tracked changes, (4) Adding comments, or any other document tasks. Do NOT use for plain text files, PDFs, or spreadsheets."

###### Frontmatter pitfalls (silently work in Claude Code, fail in Copilot CLI)

Parser-strictness rules trip up long descriptions. Each passes Claude Code's lenient frontmatter parser and fails Copilot CLI's spec-compliant one — meaning a skill can land that loads fine for the author but breaks every other consumer.

1. **No `": "` (colon + space) inside the description.** The `description` value is a YAML plain scalar (YAML 1.2 §7.3.3); `": "` is reserved as the key/value separator, so a strict parser rejects the line. Use ` — ` (em-dash) or `, ` instead. If `": "` is genuinely needed, switch to a folded block scalar (`description: >-` with the body indented on the next line).
   - Bad: `…via the slash command: runs end-to-end…`
   - Good: `…via the slash command — runs end-to-end…`

2. **`description` ≤ 1024 characters.** Copilot CLI rejects longer descriptions outright (`Skill description must be at most 1024 characters`). Target ≤ 500 chars. Keep operational detail in the body; the description is for discovery only.

**Always validate before committing:**

```bash
python skills/create-skill/scripts/quick_validate.py --require-version skills/<your-skill>/
```

`quick_validate.py` catches both pitfalls (PyYAML rejects `": "` with `mapping values are not allowed here` plus the offending column; the 1024 check is explicit). The repo's pre-commit hook also runs the validator on every staged `SKILL.md`, but running it manually during authoring gives a faster feedback loop.

**Editing a shipped skill counts.** This class of break most often lands via an *edit* to an existing description weeks after creation, not at creation time — so re-run `quick_validate.py` after ANY change to `name` or `description`, on existing skills as well as new ones. Do not lean on the pre-commit hook to catch it: `core.hooksPath` is per-clone (active only after `bash scripts/install-hooks.sh`) and `git commit --no-verify` skips it, so an unvalidated edit can ship and only fail at load time in a stricter consumer like Copilot CLI.

###### Required: `metadata.version`

- Set `metadata.version` to a quoted major.minor string, starting at `"1.0"`. An unquoted `1.0` parses as a number.
- Bump the minor on any substantive change to any file in the skill directory. A typo or pure reformatting needs no bump.
- Bump the major on a breaking change: trigger scope, arguments, or removed behavior.
- Add `metadata.upstream: "<upstream repo root URL>"` to a skill vendored from another repo.
- Run `quick_validate.py --require-version` to check both keys.

###### Optional: `disable-model-invocation`

Set `disable-model-invocation: true` to make a skill slash-only. It stays invocable through its `/command`, but Claude will not auto-trigger it from a description match. Reach for it when auto-firing on a loose natural-language match would be harmful or wasteful:

- Destructive, hard-to-reverse, or outward-facing actions (opening PRs/MRs, pushing, deleting, publishing, external sync).
- Heavy setup or bootstrap ops that scaffold files or mutate repo or global config (`qmd-project`, `claude-allow-home`). Check the caveat below first.

Default: leave it unset so auto-invocation stays on. Most skills (writers, summarizers, generators, research, personas, modes) should auto-trigger, because that is their whole value.

When you set it, also add `agents/openai.yaml` with `allow_implicit_invocation: false` as a direct child of a top-level `policy:` key, in block style. Codex ignores `disable-model-invocation`, so this file keeps the skill out of Codex's implicit list.

**Never set it on a delegation target.** The flag removes the skill from the Skill tool
completely, not only from auto-matching. Another skill that invokes it as a step then fails with
`cannot be used with Skill tool`. The delegation is dead, and it still looks wired. Look for
inbound callers before you set the flag — the README `Depends on` column names them. When a skill
writes into the user's repo *and* is a delegation target, the guard is that skill's own
confirmation gate, not this flag.

Beyond `name`, `description`, `disable-model-invocation`, `argument-hint`, `context`, `agent`, `model`, `license`, `allowed-tools`, `disallowed-tools`, and `metadata`, do not include other fields in YAML frontmatter.

##### Body

Write instructions for using the skill and its bundled resources.

#### Prompt-Audit Gate (before the skill is reported done)

A SKILL.md is a prompt. Prompts carry dated patterns written against an older model — a pinned
model id, a deprecated parameter shape, a workaround the current model no longer needs, an
instruction so prescriptive it now lowers output quality. None of that announces itself, and no
structural validator catches it. Audit for it before calling the skill finished.

Where the agent provides the `claude-api` skill, invoke its `prompt-audit` subcommand, scoped to
the skill directory just written. Pass the subcommand bare — it routes by an exact match against
that skill's subcommand table, and a trailing scope stops it matching; name the scope in the
surrounding request instead. Let the audit infer its own target model and state that assumption;
do not pin a model id, it rots.

The audit returns a report and a proposed diff, and applies nothing on its own:

- Fix every **factual** finding — a stale model id, a deprecated parameter, a reference to
  something that does not exist.
- A finding that would change what the skill **requires of its reader** is drafted and shown to
  the user, never applied silently. The proposed diff is a draft, not a patch to apply.
- Report what the audit found and what was done with each finding.

No `claude-api` skill available (Copilot CLI, Gemini CLI, and other consumers that do not provide
it) → say the audit was skipped and why, and do not hand-roll a substitute. A skipped audit does
not block the skill.

### Step 5: Packaging a Skill

When the skill ships as a file (for example, an upload to a Claude app), package it into a .skill file. Skip this step when a sync hook loads the skill from the repo. The packaging process validates the skill first:

- **Before packaging**, re-run `bash scripts/check-universality.sh` from the repo root (whole-repo scan) to confirm the skill contains no personal data, secrets, or employer-specific content. The pre-commit hook enforces the same check, but running it here gives a faster signal.

```bash
scripts/package_skill.py <path/to/skill-folder>
```

Optional output directory specification:

```bash
scripts/package_skill.py <path/to/skill-folder> ./dist
```

The packaging script will:

1. **Validate** the skill automatically, checking:

   - YAML frontmatter format and required fields
   - Skill naming conventions and directory structure
   - Description presence, length and characters
   - No bare `$<digit>` in the body

2. **Package** the skill if validation passes, creating a .skill file named after the skill (e.g., `my-skill.skill`) that includes all files and maintains the proper directory structure for distribution. The .skill file is a zip file with a .skill extension.

If validation fails, the script will report the errors and exit without creating a package. Fix any validation errors and run the packaging command again.

### Step 6: Iterate

After testing the skill, users may request improvements. Often this happens right after using the skill, with fresh context of how the skill performed.

**Iteration workflow:**

1. Use the skill on real tasks
2. Notice struggles or inefficiencies
3. Identify how SKILL.md or bundled resources should be updated
4. Implement changes and test again

Before distributing, run a behavioral eval loop — see [references/testing.md](references/testing.md) for the process (per-prompt success criteria, mixed prompt buckets, 3–5 trials, run isolation, fix-description-first).
