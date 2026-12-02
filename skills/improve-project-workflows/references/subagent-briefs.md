# Subagent briefs

Build one brief per angle below. Spawn every subagent in one message. Fill in each placeholder.

## Shared brief

Copy this text into every brief, then add the angle text.

---

Do not edit files. You are a read-only explorer. Other explorers look at the same repo from other angles in parallel. Stay on your angle and go deep.

## Repo

{REPO_PATH}

## Hotspots

These files changed the most in the window, ranked by commits × complexity. Start with them, but do not stop at them.

{HOTSPOT_TOP_15}

## Your angle

{ANGLE_TEXT}

## Rules

- Cite a `file:line` for each finding.
- A finding with no `file:line` gets the label "guess". Never state a guess as a fact.
- Never invent a convention. Report only what the code, a doc, a config or a commit shows.
- Quote short. Never paste whole files.

## Output

Return one table of at most 25 rows, most important first, then a short list of open questions.

| kind | finding | source | label |
|---|---|---|---|
| term, invariant, business rule, gotcha or repeated step | one line | `file:line` | sourced or guess |

For a repeated step, give the ordered steps and the files each step changes.

---

## Angles

### Structure

Map how the repo is organized: top-level directories, packages or modules, layers, entry points, generated code, and the build, test and lint commands. Find where each hotspot sits. Find conventions the layout shows, such as where a new module or test goes, and cite the files that show them.

### Domain and data

Find the domain terms and what each one means in this code. Find the data model: schemas, migrations, entities, enums and units. Find invariants and business rules: validation, state transitions, limits and permissions. Find gotchas, for example a field with a name that does not match its use, or an order of operations that must not change.

### Workflows

Find steps that repeat, such as deploy, migration, release and add an endpoint. Look in scripts, task runners, CI config, docs and runbooks. For each workflow, list the ordered steps and the files one run of it changes. Compare those files with the hotspot list and name the matches.

### Health

Find where the repo is fragile: tests that are missing or skipped, lint or type gates, CI checks, TODO, FIXME and HACK markers, error handling, and flaky or slow areas. Focus on the hotspots. Name gotchas that a change in a hotspot can trip.
