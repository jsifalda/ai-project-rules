# Fix dra validator false FAIL on list items with colons

- The validator reported a filled field as empty when its list items contained a colon, such as "Cap basis: per decision vs per breach" under "Conflicting evidence:".
- Why: agents then rewrote correct answers just to pass the check.
- The validator still fails a field that is really empty, also when a template line such as "What would change this answer:" follows it directly.
- `run_tests.sh` now runs from any folder.
