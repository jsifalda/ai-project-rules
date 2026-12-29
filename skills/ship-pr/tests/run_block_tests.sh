#!/usr/bin/env bash
# Run from anywhere: bash tests/run_block_tests.sh
# Runs the Phase 3 bash blocks of SKILL.md with stand-in gh and glab. No network.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SKILL="$HERE/../SKILL.md"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
bad=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (want '$3', got '$2')"; bad=1; fi; }
has() { if grep -qF -- "$2" "$3"; then echo "ok   $1"; else echo "FAIL $1 (no '$2')"; bad=1; fi; }
hasnt() { if grep -qF -- "$2" "$3" 2>/dev/null; then echo "FAIL $1 (found '$2')"; bad=1; else echo "ok   $1"; fi; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "pr create")
    [ -z "${OPEN:-}" ] || { echo "already exists" >&2; exit 1; }
    while [ $# -gt 0 ]; do [ "$1" != --body ] || printf '%s' "$2" > "$OUT/body"; shift; done
    echo https://github.com/acme/widget/pull/7 ;;
  "pr list")
    # The real gh finds nothing for an owner:branch head
    while [ $# -gt 0 ]; do
      case "$1" in --head) case "$2" in *:*) exit 0 ;; esac ;; -q) FILTER="$2" ;; esac; shift
    done
    # Same branch name three times: another contributor's fork, origin, your fork
    [ -z "${OPEN:-}" ] || jq -r "$FILTER" <<'JSON'
[{"url":"https://github.com/acme/widget/pull/3","isCrossRepository":true,"headRepositoryOwner":{"login":"other"}},
 {"url":"https://github.com/acme/widget/pull/7","isCrossRepository":false,"headRepositoryOwner":{"login":"acme"}},
 {"url":"https://github.com/acme/widget/pull/8","isCrossRepository":true,"headRepositoryOwner":{"login":"tester"}}]
JSON
    ;;
  "pr comment")
    [ -z "${NOTE_FAIL:-}" ] || { echo "comment denied" >&2; exit 1; }
    printf '%s' "$3" > "$OUT/note-target"
    while [ $# -gt 0 ]; do [ "$1" != --body ] || printf '%s' "$2" > "$OUT/note"; shift; done ;;
  "pr view") echo tester ;;
  "repo view") echo acme/widget ;;
  "repo fork") git remote add fork "$FORK" 2>/dev/null || : ;;
  "api "*) case "$*" in *user*) echo tester ;; esac ;;
esac
STUB
cat > "$T/bin/glab" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "mr create")
    [ -z "${OPEN:-}" ] || { echo "already exists" >&2; exit 1; }
    while [ $# -gt 0 ]; do [ "$1" != --description ] || printf '%s' "$2" > "$OUT/body"; shift; done ;;
  "mr note")
    [ -z "${NOTE_FAIL:-}" ] || { echo "comment denied" >&2; exit 1; }
    printf '%s' "$3" > "$OUT/note-target"
    while [ $# -gt 0 ]; do [ "$1" != -m ] || printf '%s' "$2" > "$OUT/note"; shift; done ;;
  "mr view") echo '{"web_url":"https://gitlab.com/acme/widget/-/merge_requests/7","iid":7,"state":"'"${MR_STATE:-opened}"'","assignees":[{"username":"tester"}]}' ;;
  "api user") echo '{"username":"tester"}' ;;
esac
STUB
chmod +x "$T/bin/gh" "$T/bin/glab"
export PATH="$T/bin:$PATH" OUT="$T/out" FORK="$T/fork.git"

git init -q --bare "$T/origin.git"; git init -q --bare "$T/fork.git"
git init -q -b main "$T/work"; cd "$T/work" || exit 1
git config user.email t@example.invalid; git config user.name t
git remote add origin "$T/origin.git"
echo x > f; git add f; git commit -q -m init; git push -q -u origin main
git checkout -q -b feat/demo; echo y > f; git commit -q -am "feat: demo"

# block <text only that block holds> → its code, placeholders filled
block() {
  awk -v m="$1" '/^```bash$/{b="";i=1;next} /^```$/{if(i&&index(b,m)){printf "%s",b;exit} i=0;next} i{b=b $0 "\n"}' "$SKILL" \
    | sed -e 's/<default-branch>/main/; s/<origin-slug>/github.com\/acme\/widget/; s/<branch-from-3a>/feat\/demo/; s/<title>/t/' \
          -e "s/^- \.\.\.\$/- ${FILL:-filled}/" \
          -e "s/PUSHED=\"<yes|no>\"/PUSHED=\"${P:-yes}\"/; s/STARTED_ON_DEFAULT=\"<yes|no>\"/STARTED_ON_DEFAULT=\"no\"/"
}
# SHELLS holds each shell present, since the skill must run in both
run() { rm -rf "$OUT"; mkdir -p "$OUT"; "$SH" "$1" > "$T/log" 2>&1; echo $?; }

SHELLS=bash; command -v zsh >/dev/null 2>&1 && SHELLS="bash zsh"
for SH in $SHELLS; do
  git update-ref -d refs/remotes/origin/feat/demo; git push -q origin :feat/demo 2>/dev/null
  block 'SCAN=$(git log' > "$T/push.sh"
  check "$SH committed push" "$(run "$T/push.sh")" 0; has "$SH first push says yes" "pushed=yes" "$T/log"
  # A single-branch clone keeps no tracking ref for the branch
  git config remote.origin.fetch +refs/heads/main:refs/remotes/origin/main
  git update-ref -d refs/remotes/origin/feat/demo
  run "$T/push.sh" >/dev/null; has "$SH repeat push says no" "pushed=no" "$T/log"
  git commit -q --allow-empty -m "feat: follow-up"
  run "$T/push.sh" >/dev/null; has "$SH follow-up push says yes" "pushed=yes" "$T/log"

  for KIND in github gitlab fork; do
    case "$KIND" in
      github) MARK='ORIGIN_SLUG="<origin-slug>"'; TARGET=https://github.com/acme/widget/pull/7 ;;
      gitlab) MARK='glab mr create'; TARGET=7 ;;
      fork)   MARK='gh repo fork --remote'; TARGET=https://github.com/acme/widget/pull/8 ;;
    esac
    N="$SH $KIND"
    fresh_fork() { git remote remove fork 2>/dev/null; git -C "$FORK" update-ref -d refs/heads/feat/demo; }
    P=yes block "$MARK" > "$T/b.sh"; P=no block "$MARK" > "$T/b-no.sh"
    check "$N block found" "$([ -s "$T/b.sh" ] && echo yes)" yes

    fresh_fork; check "$N new" "$(OPEN='' run "$T/b.sh")" 0
    has "$N new body has the section" "**Not verified**" "$OUT/body"
    check "$N new posts no comment" "$([ -e "$OUT/note" ] && echo note)" ""

    fresh_fork; export OPEN=1
    check "$N open" "$(run "$T/b.sh")" 0
    has "$N open comment names the commit" "## Verification of $(git rev-parse --short HEAD)" "$OUT/note"
    has "$N open comment has the section" "**Not verified**" "$OUT/note"
    check "$N open comment goes to the right request" "$(cat "$OUT/note-target")" "$TARGET"
    hasnt "$N open comment has no summary" "## Summary" "$OUT/note"

    fresh_fork; export NOTE_FAIL=1
    check "$N failed comment still ships" "$(run "$T/b.sh")" 0
    has "$N failed comment warns" "WARN: verification comment failed" "$T/log"
    has "$N failed comment still reports the url" "pr=https://" "$T/log"
    unset NOTE_FAIL

    # The fork block asks the fork itself, which the run above left at HEAD.
    check "$N nothing new" "$(run "$T/b-no.sh")" 0
    check "$N nothing new posts no comment" "$([ -e "$OUT/note" ] && echo note)" ""
    has "$N nothing new says so" "WARN: verification not posted" "$T/log"

    if [ "$KIND" = fork ]; then
      git commit -q --allow-empty -m "feat: fork follow-up"
      check "$N follow-up push" "$(run "$T/b.sh")" 0
      has "$N follow-up push posts a comment" "## Verification of $(git rev-parse --short HEAD)" "$OUT/note"
    fi
    if [ "$KIND" = gitlab ]; then
      for MR_STATE in closed merged; do
        export MR_STATE
        check "$N $MR_STATE MR stops" "$(run "$T/b.sh")" 1
        has "$N $MR_STATE MR says why" "ABORT: branch pushed; MR not created" "$T/log"
        check "$N $MR_STATE MR gets no comment" "$([ -e "$OUT/note" ] && echo note)" ""
      done
      export MR_STATE=closed
      check "$N created MR ships in any state" "$(OPEN='' run "$T/b.sh")" 0
      has "$N created MR reports the url" "pr=https://" "$T/log"
      unset MR_STATE
    fi

    fresh_fork
    awk '{print} /^## Summary$/{print "- a"; print ""; print "## Verification"; print "EARLIER"; print ""}' "$T/b.sh" > "$T/b-two.sh"
    check "$N heading twice" "$(run "$T/b-two.sh")" 0
    hasnt "$N heading twice keeps only the last" "EARLIER" "$OUT/note"
    has "$N heading twice still posts" "**Not verified**" "$OUT/note"
    unset OPEN

    fresh_fork
    awk '/^## Summary$/{skip=1} /^## Verification$/{skip=0} !skip' "$T/b.sh" > "$T/b-top.sh"
    check "$N heading on the first line" "$(run "$T/b-top.sh")" 0
    check "$N heading on the first line is kept" "$(head -1 "$OUT/body" 2>/dev/null)" "## Verification"

    grep -v '^## Verification$' "$T/b.sh" > "$T/b-miss.sh"
    check "$N missing section stops" "$(run "$T/b-miss.sh")" 1
    has "$N missing section says why" "ABORT: PR body has no filled ## Verification section" "$T/log"
    check "$N missing section opens nothing" "$([ -e "$OUT/body" ] && echo body)" ""
    awk '/^BODY$/{skip=0} !skip{print} /^## Verification$/{skip=1; print "  "}' "$T/b.sh" > "$T/b-empty.sh"
    check "$N empty section stops" "$(run "$T/b-empty.sh")" 1
    check "$N empty section opens nothing" "$([ -e "$OUT/body" ] && echo body)" ""
    awk '{print} /^## Summary$/{print "- ..."}' "$T/b.sh" > "$T/b-dots.sh"
    check "$N dots outside the section still ship" "$(run "$T/b-dots.sh")" 0
    FILL=... block "$MARK" > "$T/b-raw.sh"
    check "$N unfilled template stops" "$(run "$T/b-raw.sh")" 1
    has "$N unfilled template says why" "ABORT: PR body has no filled ## Verification section" "$T/log"
    check "$N unfilled template opens nothing" "$([ -e "$OUT/body" ] && echo body)" ""
  done
done
[ "$bad" = 0 ] && echo "all ok"
exit "$bad"
