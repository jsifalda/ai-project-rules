#!/bin/sh
# Regression tests. Run from the skill root: sh tests/run_tests.sh
# Fixtures are built in a temp dir, because a committed SKILL.md with a bare $<digit> would fail the pre-commit validator.
set -u
V=scripts/quick_validate.py; ok=0
D=$(mktemp -d) || exit 1
trap 'rm -rf "$D"' EXIT

fixture() { # dir name, body line
  mkdir -p "$D/$1"
  printf -- '---\nname: %s\ndescription: test skill\nmetadata:\n  version: "1.0"\n---\n\n%s\n' "$1" "$2" > "$D/$1/SKILL.md"
}
pass() { python3 $V --require-version "$D/$1" >/dev/null || { echo "FAIL $1 should pass"; ok=1; }; }
fail() { python3 $V --require-version "$D/$1" >/dev/null && { echo "FAIL $1 should fail"; ok=1; }; }

fixture bare-one 'printf "%s" "$1"';        fail bare-one
fixture bare-ten 'echo $10';                fail bare-ten
fixture double-escape 'echo \\$1';          fail double-escape
fixture braced 'printf "%s" "${1}"';        pass braced
fixture word-after 'echo $1abc';            pass word-after
fixture escaped 'costs \$1.00';             pass escaped
fixture accent-after 'echo $1é';            fail accent-after
fixture arabic-digit 'echo $١';             pass arabic-digit
mkdir -p "$D/front-only"
printf -- '---\nname: front-only\ndescription: costs $1\nmetadata:\n  version: "1.0"\n---\n\nbody\n' > "$D/front-only/SKILL.md"
pass front-only

python3 $V "$D/bare-one" | grep -q "line 8: bare positional parameter '\$1'" || { echo "FAIL bare-one message names line 8"; ok=1; }

longdesc() { # dir name, length
  mkdir -p "$D/$1"
  printf -- '---\nname: %s\ndescription: %s\nmetadata:\n  version: "1.0"\n---\n\nbody\n' "$1" "$(python3 -c "print('a'*$2)")" > "$D/$1/SKILL.md"
}
longdesc d250 250; pass d250
longdesc d260 260; pass d260
longdesc d1024 1024; pass d1024
longdesc d1025 1025; fail d1025
python3 $V "$D/d260" 2>&1 >/dev/null | grep -q "Warning: description is 260 characters. Target is 250 or fewer." || { echo "FAIL d260 warns"; ok=1; }
[ -z "$(python3 $V "$D/d250" 2>&1 >/dev/null)" ] || { echo "FAIL d250 no warning"; ok=1; }
mkdir -p "$D/r390"
printf -- '---\nname: r390\ndescription: RESTRICTED-INVOCATION %s\nmetadata:\n  version: "1.0"\n---\n\nbody\n' "$(python3 -c "print('a'*368)")" > "$D/r390/SKILL.md"
[ -z "$(python3 $V "$D/r390" 2>&1 >/dev/null)" ] || { echo "FAIL r390 no warning"; ok=1; }

PY=$(command -v python3)
mkdir -p "$D/noyaml" "$D/fakebin" "$D/emptybin"
echo 'raise ModuleNotFoundError("No module named yaml")' > "$D/noyaml/yaml.py"
printf '#!/bin/sh\necho "$QUICK_VALIDATE_UV_REEXEC $*" > "%s/uv-args"\n' "$D" > "$D/fakebin/uv"
chmod +x "$D/fakebin/uv"
PATH="$D/fakebin:$PATH" PYTHONPATH="$D/noyaml" "$PY" $V --require-version "$D/d500"
grep -qx "1 run --quiet --no-project --with pyyaml python $(pwd)/$V --require-version $D/d500" "$D/uv-args" \
  || { echo "FAIL no yaml re-execs under uv with guard set"; ok=1; }
PATH="$D/emptybin" PYTHONPATH="$D/noyaml" "$PY" $V "$D/d500" 2>&1 | grep -q "Install uv" \
  || { echo "FAIL no yaml and no uv gives install hint"; ok=1; }
QUICK_VALIDATE_UV_REEXEC=1 PATH="$D/fakebin:$PATH" PYTHONPATH="$D/noyaml" "$PY" $V "$D/d500" 2>&1 | grep -q "still missing" \
  || { echo "FAIL guard set stops a second re-exec"; ok=1; }
rm -f "$D/uv-args"
PATH="$D/fakebin:$PATH" PYTHONPATH="$D/noyaml" "$PY" scripts/package_skill.py "$D/d500" "$D" 2>&1 \
  | grep -q "No module named yaml" || { echo "FAIL import with no yaml raises ImportError"; ok=1; }
[ ! -e "$D/uv-args" ] || { echo "FAIL import with no yaml must not re-exec under uv"; ok=1; }

[ $ok -eq 0 ] && echo "ALL TESTS PASS"
exit $ok
