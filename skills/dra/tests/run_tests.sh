#!/bin/sh
# Regression tests. Run from any folder: sh skills/dra/tests/run_tests.sh
set -u
cd "$(dirname "$0")/.." || exit 1
F=tests/fixtures; S=scripts; ok=0
python3 $S/validate_answer.py --answer $F/valid_answer.md >/dev/null || { echo "FAIL valid_answer should pass"; ok=1; }
python3 $S/validate_answer.py --answer $F/invalid_answer.md >/dev/null && { echo "FAIL invalid_answer should fail"; ok=1; }
n=$(python3 $S/validate_answer.py --answer $F/empty_fields.md | grep -c "empty")
[ "$n" -eq 2 ] || { echo "FAIL empty_fields should report 2 empty fields, got $n"; ok=1; }
python3 $S/validate_answer.py --answer $F/list_with_colons.md >/dev/null || { echo "FAIL list_with_colons should pass"; ok=1; }
python3 $S/validate_answer.py --answer $F/template_line_after_label.md | grep -q "Conflicting evidence empty" || { echo "FAIL template_line_after_label should report Conflicting evidence empty"; ok=1; }
[ $ok -eq 0 ] && echo "ALL TESTS PASS"
exit $ok
