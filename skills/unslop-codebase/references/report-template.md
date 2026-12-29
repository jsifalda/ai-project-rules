# Report template

- Take every number from `<run>/report.json`. Need a sum → add up `net_lines` with a command.
- Write plain, short lines. No filler, no praise, no method story.
- Leave out an empty section, except Coverage.
- Many entries → show the top ones by `net_lines`, then `<n> more in report.json`.
- Unread files → start the first line with `INCOMPLETE:`.
- Bugs or test gaps that share `possible_duplicate_of` and have one cause → one entry. Count it once.
- Slop claim and bug with one cause → name the bug in the removal group.
- `merged_into` set → leave the claim out, because its lines count elsewhere. Exception: `net_lines` is negative → name that edit in its `with` group, and add the number.
- Removal group → claims with the same risk that one change can remove. Keep `with` partners in one group, at their highest risk.
- Check that the group lines add up to `totals.net_lines`.
- Status `tidy` → no line saved. Linked by `with` to a group → name that edit in the group, and add its `net_lines`, which can be negative. Else give the count only.

```markdown
**<net_lines> lines of <lines_read> can go, <percent>%. <n> confirmed bugs.**

## Confirmed bugs
- `<file:line>` <input or state> → <wrong result>

## Slop by type
| Type | Lines | Low | Medium | High | Top places |
|---|---|---|---|---|---|
| <type> | <n> | <n> | <n> | <n> | `<file:line>`, `<file:line>` |

## Removal groups, safest first
1. <what goes>: <n> lines, <risk> risk. `<file:line>`, `<file:line>`. Proof: <check to run after the removal>

## Test gaps
- `<file:line>` <behaviour no test would catch>

## Uncertain
- `<file:line>` <claim>. Missing check: <check>

## Tidy-ups
<n> claims save no line. See report.json.

## Looks like slop, is needed
- `<file:line>` <reason it stays>

## Coverage
- Read: <files_read> files, <lines_read> lines. The readers report this themselves.
- Skipped: <n> <reason>, <n> <reason>
- Not read: <files>, or none
- Deleted claims that stayed invalid: <n>, or leave out this line
- Catalog: refreshed with <n> new patterns, or bundled only because <reason>
- Skeptic: independent, or not independent because <reason>
- Audited folder: <result of step 7>
- All removals tested together: yes, or no because <reason>
- Run folder: `<run>`
```
