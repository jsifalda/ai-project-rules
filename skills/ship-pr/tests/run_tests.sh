#!/usr/bin/env bash
# Run from anywhere: bash tests/run_tests.sh
# No network: gh is a stub, and a github.com URL is rewritten by insteadOf to a local bare repo.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/../scripts/pr-screenshots.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
bad=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (want '$3', got '$2')"; bad=1; fi; }

# The user's git config must not leak in. The repo sets its own identity below.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
if [ "$1 $2" = "repo view" ]; then echo "${GH_VIS-PRIVATE}"; exit 0; fi
exit 1
STUB
chmod +x "$T/bin/gh"
export GH_LOG="$T/gh.log"
export PATH="$T/bin:$PATH"

git init -q --bare "$T/origin.git"
REPO="$T/work"
git init -q -b feat/demo "$REPO"
cd "$REPO" || exit 1
git config user.email t@example.invalid; git config user.name t
git remote add origin https://github.com/acme/widget.git
git config "url.$T/origin.git.insteadOf" https://github.com/acme/widget.git
echo x > f; git add f; git commit -q -m init

# Fixture files in a folder that is not ui-screenshots
mkdir -p "$T/shots"
printf 'png-one' > "$T/shots/one.png"
printf 'png-two' > "$T/shots/two.PNG"
printf 'bad' > "$T/shots/has space.png"
printf 'txt' > "$T/shots/notes.txt"
ln -s "$T/shots/one.png" "$T/shots/link.png"

run() { bash "$SCRIPT" "$@" >"$T/stdout" 2>"$T/stderr"; echo $?; }
refs() { git -C "$T/origin.git" for-each-ref refs/ui-screenshots | wc -l | tr -d ' '; }

check "no image exits 2" "$(run)" 2
grep -q '^usage:' "$T/stderr"; check "no image prints usage" "$?" 0
check "unknown option exits 2" "$(run --bogus "$T/shots/one.png")" 2

check "unsafe name exits 0" "$(run "$T/shots/has space.png")" 0
grep -q 'unsafe character' "$T/stderr"; check "unsafe name warns" "$?" 0
check "unsafe name prints nothing" "$(wc -c < "$T/stdout" | tr -d ' ')" 0

check "symlink exits 0" "$(run "$T/shots/link.png")" 0
grep -q 'a symlink' "$T/stderr"; check "symlink warns" "$?" 0
check "symlink prints nothing" "$(wc -c < "$T/stdout" | tr -d ' ')" 0

check "non-image exits 0" "$(run "$T/shots/notes.txt")" 0
grep -q 'not a png' "$T/stderr"; check "non-image warns" "$?" 0

check "skipped runs pushed nothing" "$(refs)" 0

GH_VIS=PUBLIC; export GH_VIS
check "public repo exits 3" "$(run "$T/shots/one.png")" 3
grep -q 'public repo' "$T/stderr"; check "public repo says why" "$?" 0
check "public repo prints nothing on stdout" "$(wc -c < "$T/stdout" | tr -d ' ')" 0
check "public repo pushes nothing" "$(refs)" 0

GH_VIS=""; export GH_VIS
check "unknown visibility exits 3" "$(run "$T/shots/one.png")" 3

GH_VIS=PRIVATE; export GH_VIS
check "private happy path exits 0" "$(run --ok-file "$T/ok.txt" "$T/shots/one.png" "$T/shots/two.PNG" "$T/shots/has space.png" "$T/shots/link.png")" 0
REFS=$(git -C "$T/origin.git" for-each-ref --format='%(refname)' refs/ui-screenshots)
case "$REFS" in refs/ui-screenshots/feat-demo/*) r=0 ;; *) r=1 ;; esac
check "one ref pushed under the safe branch name" "$r" 0
SHA=${REFS##*/}
head -1 "$T/stdout" | grep -qx '## Screenshots'; check "block opens with the heading" "$?" 0
grep -qxF "![one.png](https://github.com/acme/widget/blob/$SHA/one.png?raw=true)" "$T/stdout"; check "link for one.png" "$?" 0
grep -qxF "![two.PNG](https://github.com/acme/widget/blob/$SHA/two.PNG?raw=true)" "$T/stdout"; check "link for two.PNG" "$?" 0
check "stdout holds only the two images" "$(grep -c '^!\[' "$T/stdout" | tr -d ' ')" 2
check "stdout has no WARN" "$(grep -c WARN "$T/stdout" | tr -d ' ')" 0
grep -q 'unsafe character' "$T/stderr"; check "skipped names warn on stderr" "$?" 0
check "ok-file lists the two uploads" "$(wc -l < "$T/ok.txt" | tr -d ' ')" 2
check "tree holds the two files" "$(git -C "$T/origin.git" ls-tree --name-only "$SHA" | tr '\n' ' ')" "one.png two.PNG "
check "PR branch has no new commit" "$(git rev-list --count HEAD)" 1
check "index stays clean" "$(git status --porcelain | wc -l | tr -d ' ')" 0

GH_VIS=PUBLIC; export GH_VIS
check "--public-ok overrides a public repo" "$(run --public-ok "$T/shots/one.png")" 0
check "--public-ok uploads" "$(grep -c '^!\[' "$T/stdout" | tr -d ' ')" 1

GH_VIS=PRIVATE; export GH_VIS
mkdir -p "$T/dup"; printf 'other' > "$T/dup/one.png"
check "duplicate name exits 0" "$(run "$T/shots/one.png" "$T/dup/one.png")" 0
grep -q 'same file name' "$T/stderr"; check "duplicate name warns" "$?" 0
check "duplicate name embeds one image" "$(grep -c '^!\[' "$T/stdout" | tr -d ' ')" 1

head -c 10485760 /dev/zero > "$T/shots/edge.png"
head -c 10485761 /dev/zero > "$T/shots/big.png"
check "size boundary exits 0" "$(run "$T/shots/edge.png" "$T/shots/big.png")" 0
grep -q 'big.png — larger than 10 MB' "$T/stderr"; check "just over 10 MB warns" "$?" 0
check "exactly 10 MB uploads" "$(grep -c 'edge.png' "$T/stdout" | tr -d ' ')" 1
check "just over 10 MB is not embedded" "$(grep -c 'big.png' "$T/stdout" | tr -d ' ')" 0

git checkout -q --detach
check "detached HEAD exits 2" "$(run "$T/shots/one.png")" 2
grep -q '^WARN: screenshots skipped — detached HEAD, run on the PR head branch' "$T/stderr"; check "detached HEAD warns" "$?" 0
git checkout -q feat/demo

# Refusal messages start with WARN: so the ship report shows them
GH_VIS=PUBLIC; export GH_VIS
run "$T/shots/one.png" >/dev/null
grep -q '^WARN: screenshots refused' "$T/stderr"; check "public refusal starts with WARN:" "$?" 0

# GitLab path: glab is a stub, no network
cat > "$T/bin/glab" <<'STUB'
#!/usr/bin/env bash
if [ "$1 $2" = "api projects/:id" ]; then echo '{"visibility":"private"}'; exit 0; fi
if [ "$2" = "--method" ] && [ "$3" = "POST" ]; then
  [ "${GLAB_UP-ok}" = ok ] || { echo "upload boom" >&2; exit 1; }
  echo '{"markdown":"![one](/uploads/abc/one.png)"}'; exit 0
fi
exit 1
STUB
chmod +x "$T/bin/glab"
GL="$T/glwork"
git init -q -b feat/demo "$GL"
git -C "$GL" remote add origin https://gitlab.com/acme/widget.git
cd "$GL" || exit 1
git config user.email t@example.invalid; git config user.name t
echo x > f; git add f; git commit -q -m init
GLAB_UP=ok; export GLAB_UP
check "glab upload ok exits 0" "$(run --ok-file "$T/glok.txt" "$T/shots/one.png")" 0
grep -qxF '![one](/uploads/abc/one.png)' "$T/stdout"; check "glab prints the markdown" "$?" 0
head -1 "$T/stdout" | grep -qx '## Screenshots'; check "glab block has the heading" "$?" 0
check "glab ok-file lists the upload" "$(wc -l < "$T/glok.txt" | tr -d ' ')" 1
GLAB_UP=fail; export GLAB_UP
check "glab upload failure exits 0" "$(run --ok-file "$T/glok.txt" "$T/shots/one.png")" 0
grep -q 'WARN: screenshots upload failed for one.png' "$T/stderr"; check "glab failure warns" "$?" 0
check "glab failure prints no line" "$(wc -c < "$T/stdout" | tr -d ' ')" 0
check "glab failure leaves the ok-file empty" "$(wc -c < "$T/glok.txt" | tr -d ' ')" 0

[ "$bad" = 0 ] && echo "all passed" || { echo "FAILED"; exit 1; }
