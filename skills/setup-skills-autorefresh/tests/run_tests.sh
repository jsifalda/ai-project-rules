#!/bin/sh
# Regression tests for scripts/sync-skills.js. Run from the skill root: sh tests/run_tests.sh
# Each case runs the hook on temp dirs, with a temp HOME and an absolute CLAUDE_CONFIG_DIR.
set -u
S="$(pwd -P)/scripts/sync-skills.js"; ok=0
D=$(mktemp -d) || exit 1
trap 'rm -rf "$D"' EXIT

SRC="$D/src"; CFG="$D/profile"
mkdir -p "$SRC/alpha" "$SRC/x" "$SRC-backup/x" "$CFG/commands" "$D/fakehome"
printf -- '---\nname: alpha\ndescription: test skill\n---\n' > "$SRC/alpha/SKILL.md"
ln -s "$SRC-backup/x" "$CFG/commands/backup-link"
ln -s "$SRC/x" "$CFG/commands/source-link"
ln -s "$SRC" "$CFG/commands/root-link"

HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG" node "$S" "$SRC" >/dev/null

[ -L "$CFG/commands/backup-link" ] || { echo "FAIL commands link into <source>-backup was removed"; ok=1; }
[ -L "$CFG/commands/source-link" ] && { echo "FAIL commands link into <source>/x was kept"; ok=1; }
[ -L "$CFG/commands/root-link" ] && { echo "FAIL commands link to <source> itself was kept"; ok=1; }
[ "$(readlink "$CFG/skills/alpha")" = "$SRC/alpha" ] || { echo "FAIL alpha not linked into CLAUDE_CONFIG_DIR/skills"; ok=1; }
[ -e "$D/fakehome/.claude/skills" ] && { echo "FAIL skills linked into HOME/.claude despite CLAUDE_CONFIG_DIR"; ok=1; }

# Agents: <D>/agents is the sibling of $SRC
mkdir -p "$D/agents"
printf -- '---\nname: worker\n---\n' > "$D/agents/worker.md"
mkdir -p "$CFG/agents"
printf 'mine\n' > "$CFG/agents/mine.md"
printf 'mine\n' > "$D/agents/mine.md"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG" node "$S" "$SRC" 2>/dev/null >/dev/null
[ "$(readlink "$CFG/agents/worker.md")" = "$D/agents/worker.md" ] || { echo "FAIL worker.md not linked into CLAUDE_CONFIG_DIR/agents"; ok=1; }
[ -L "$CFG/agents/mine.md" ] && { echo "FAIL non-symlink agents/mine.md was replaced"; ok=1; }
[ "$(cat "$CFG/agents/mine.md")" = "mine" ] || { echo "FAIL non-symlink agents/mine.md was changed"; ok=1; }
ln -s "$D/fakehome" "$CFG/agents/foreign.md"
rm "$D/agents/worker.md"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG" node "$S" "$SRC" >/dev/null 2>&1
[ -L "$CFG/agents/worker.md" ] && { echo "FAIL stale agents/worker.md link was not pruned"; ok=1; }
[ -L "$CFG/agents/foreign.md" ] || { echo "FAIL unmanaged agents symlink was removed"; ok=1; }
[ -f "$CFG/agents/mine.md" ] || { echo "FAIL agents/mine.md removed on prune"; ok=1; }

CFG2="$D/profile2"; SRC2="$D/s2/src"
mkdir -p "$SRC2/beta"
printf -- '---\nname: beta\ndescription: t\n---\n' > "$SRC2/beta/SKILL.md"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG2" node "$S" "$SRC2" >/dev/null
[ -e "$CFG2/agents" ] && { echo "FAIL agents dir created without an agents sibling"; ok=1; }

# Agents: first source wins, and deleting a whole agents folder prunes its links
CFG3="$D/profile3"; A1="$D/c1/src"; A2="$D/c2/src"
mkdir -p "$A1" "$A2" "$D/c1/agents" "$D/c2/agents"
printf 'one\n' > "$D/c1/agents/dup.md"; printf 'two\n' > "$D/c2/agents/dup.md"; printf 'x\n' > "$D/c2/agents/only2.md"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG3" node "$S" "$A1" "$A2" >/dev/null 2>&1
[ "$(readlink "$CFG3/agents/dup.md")" = "$D/c1/agents/dup.md" ] || { echo "FAIL agent conflict did not keep the first source"; ok=1; }
rm -rf "$D/c2/agents"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG3" node "$S" "$A1" "$A2" >/dev/null 2>&1
[ -L "$CFG3/agents/only2.md" ] && { echo "FAIL link into a deleted agents folder was not pruned"; ok=1; }
[ -L "$CFG3/agents/dup.md" ] || { echo "FAIL first-source agent link was removed"; ok=1; }
ln -s "$D/fakehome" "$CFG3/agents/mine2.md"; printf 'x\n' > "$D/c1/agents/mine2.md"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$CFG3" node "$S" "$A1" "$A2" >/dev/null 2>&1
[ "$(readlink "$CFG3/agents/mine2.md")" = "$D/fakehome" ] || { echo "FAIL unmanaged agent symlink was replaced by a source agent"; ok=1; }

# Codex target: skills, agent TOML, policy warning. CODEX_HOME is an absolute temp dir.
FH="$D/fakehome"; CH="$D/codexhome"; XSRC="$D/x1/src"; XAG="$D/x1/agents"; NOCL="$D/no-claude"
mkdir -p "$XSRC/cskill" "$XSRC/dmi" "$XAG" "$CH/skills/.system" "$CH/agents"
printf -- '---\nname: cskill\ndescription: t\n---\n' > "$XSRC/cskill/SKILL.md"
printf -- '---\nname: dmi\ndescription: t\ndisable-model-invocation: true\n---\n' > "$XSRC/dmi/SKILL.md"
printf 'sys\n' > "$CH/skills/.system/keep.txt"
RXSRC=$(cd "$XSRC" && pwd -P)
ln -s "$RXSRC/gone" "$CH/skills/stale"
ln -s "$FH" "$CH/skills/foreign"
printf -- '---\nname: scout\ndescription: finds things\ntools: Read, Grep, Glob, Bash\n---\nScout body\n' > "$XAG/scout.md"
printf -- '---\nname: worker\ndescription: edits\ntools: Read, Edit, Write, Bash\n---\nWorker body\n' > "$XAG/worker.md"
printf -- '---\nname: multi\ndescription: m\ntools: Read, MultiEdit\n---\nM\n' > "$XAG/multi.md"
printf -- '---\nname: nodesc\ntools: Read\n---\nN\n' > "$XAG/nodesc.md"
printf -- '---\nname: folded\ndescription: >-\n  long text\n---\nF\n' > "$XAG/folded.md"
printf '# managed-by: sync-skills\nname = "folded"\n' > "$CH/agents/folded.toml"
printf -- '---\nname: flow\ndescription: f\ntools: [Read]\n---\nF\n' > "$XAG/flow.md"
printf -- '---\nname: blist\ndescription: b\ntools:\n  - Read\n---\nB\n' > "$XAG/blist.md"
printf -- '---\nname: bracket\ndescription: "[Internal] helper"\ntools: Read\n---\nK\n' > "$XAG/bracket.md"
printf -- '---\nname:\ndescription: n\n---\nN\n' > "$XAG/noname.md"
printf -- '---\nname: mlq\ndescription: "multi\n  line"\n---\nM\n' > "$XAG/mlq.md"
printf -- '---\nname: mlp\ndescription: first part\n  second part\n---\nP\n' > "$XAG/mlp.md"
printf -- '---\nname: mlb\ndescription: first part\n\n  after blank\n---\nB\n' > "$XAG/mlb.md"
printf -- '---\nname: unterm\ndescription: "unterminated\n---\nU\n' > "$XAG/unterm.md"
printf -- '---\nname: lit\ndescription: |\n---\nL\n' > "$XAG/lit.md"
printf -- '---\nname: map\ndescription: m\ntools: {a: 1}\n---\nM\n' > "$XAG/map.md"
printf -- '---\nname: quoter\ndescription: "Q desc"\n---\nline "one"\nline two\n' > "$XAG/quote.md"
printf -- '---\nname: mine\ndescription: d\n---\nsource\n' > "$XAG/mine.md"
printf 'custom = 1\n' > "$CH/agents/mine.toml"; cp "$CH/agents/mine.toml" "$D/mine.toml.orig"
printf '# managed-by: sync-skills\nname = "old"\n' > "$CH/agents/old.toml"
printf 'other = 1\n' > "$CH/agents/other.toml"
HOME="$FH" CODEX_HOME="$CH" CLAUDE_CONFIG_DIR="$NOCL" node "$S" --target codex "$XSRC" >"$D/cx.out" 2>"$D/cx.err"
[ "$(readlink "$CH/skills/cskill")" = "$XSRC/cskill" ] || { echo "FAIL codex: cskill not linked into CODEX_HOME/skills"; ok=1; }
[ -e "$FH/.codex" ] && { echo "FAIL codex: HOME/.codex created despite CODEX_HOME"; ok=1; }
[ -e "$FH/.claude" ] && { echo "FAIL codex: HOME/.claude created in codex mode"; ok=1; }
[ -e "$NOCL" ] && { echo "FAIL codex: CLAUDE_CONFIG_DIR touched in codex mode"; ok=1; }
[ -L "$CH/skills/stale" ] && { echo "FAIL codex: stale managed skill link was not pruned"; ok=1; }
[ -L "$CH/skills/foreign" ] || { echo "FAIL codex: unmanaged skills symlink was removed"; ok=1; }
[ "$(cat "$CH/skills/.system/keep.txt")" = "sys" ] || { echo "FAIL codex: skills/.system real dir was touched"; ok=1; }
grep -q 'Synced 2 skills (.*), 6 agents' "$D/cx.out" || { echo "FAIL codex: summary line wrong: $(cat "$D/cx.out")"; ok=1; }
[ "$(head -n 1 "$CH/agents/scout.toml")" = "# managed-by: sync-skills" ] || { echo "FAIL codex: scout.toml marker missing"; ok=1; }
grep -qx 'sandbox_mode = "read-only"' "$CH/agents/scout.toml" || { echo "FAIL codex: scout.toml lacks sandbox_mode"; ok=1; }
grep -q '^developer_instructions = ' "$CH/agents/scout.toml" || { echo "FAIL codex: scout.toml lacks developer_instructions"; ok=1; }
[ -f "$CH/agents/worker.toml" ] || { echo "FAIL codex: worker.toml missing"; ok=1; }
grep -q 'sandbox_mode' "$CH/agents/worker.toml" && { echo "FAIL codex: worker.toml has sandbox_mode"; ok=1; }
grep -q 'sandbox_mode' "$CH/agents/multi.toml" && { echo "FAIL codex: MultiEdit agent got read-only sandbox_mode"; ok=1; }
[ -e "$CH/agents/nodesc.toml" ] && { echo "FAIL codex: agent with no description was written"; ok=1; }
grep -q 'agent nodesc skipped for Codex, no description' "$D/cx.err" || { echo "FAIL codex: no skip warning for nodesc"; ok=1; }
[ -e "$CH/agents/folded.toml" ] && { echo "FAIL codex: managed toml of a skipped block-scalar agent was kept"; ok=1; }
grep -q 'agent folded skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: no skip warning for folded"; ok=1; }
grep -q 'agent flow skipped for Codex, "tools" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: flow-list tools not skipped"; ok=1; }
grep -q 'agent blist skipped for Codex, "tools" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: block-list tools not skipped"; ok=1; }
grep -q 'agent noname skipped for Codex, "name" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: bare name: not skipped"; ok=1; }
grep -q 'agent mlq skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: multi-line quoted description not skipped"; ok=1; }
grep -q 'agent mlp skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: multi-line plain description not skipped"; ok=1; }
grep -q 'agent mlb skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: mlb not skipped"; ok=1; }
grep -q 'agent unterm skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: unterm not skipped"; ok=1; }
grep -q 'agent lit skipped for Codex, "description" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: lit not skipped"; ok=1; }
grep -q 'agent map skipped for Codex, "tools" is not a one-line value' "$D/cx.err" || { echo "FAIL codex: map not skipped"; ok=1; }
grep -qx 'description = "\[Internal\] helper"' "$CH/agents/bracket.toml" 2>/dev/null || { echo "FAIL codex: quoted description starting with [ was skipped"; ok=1; }
grep -qx 'name = "quoter"' "$CH/agents/quote.toml" || { echo "FAIL codex: quote.toml name not taken from frontmatter"; ok=1; }
EXP='line "one"
line two'
node -e 'const l=require("fs").readFileSync(process.argv[1],"utf8").split("\n").find((x)=>x.startsWith("developer_instructions = "));const k="developer_instructions = ";process.exit(l&&JSON.parse(l.slice(k.length))===process.argv[2]?0:1)' "$CH/agents/quote.toml" "$EXP" || { echo "FAIL codex: quote and newline did not round-trip"; ok=1; }
cmp -s "$CH/agents/mine.toml" "$D/mine.toml.orig" || { echo "FAIL codex: unmanaged mine.toml was changed"; ok=1; }
grep -q 'mine.toml exists and is not managed' "$D/cx.err" || { echo "FAIL codex: no warning for unmanaged mine.toml"; ok=1; }
[ -e "$CH/agents/old.toml" ] && { echo "FAIL codex: stale managed agent toml was not pruned"; ok=1; }
[ -f "$CH/agents/other.toml" ] || { echo "FAIL codex: unmanaged toml without a source was pruned"; ok=1; }
find "$CH/agents" -name '*.md' | grep -q . && { echo "FAIL codex: .md agent entries created in codex mode"; ok=1; }
grep -q 'WARNING: 1 skill(s) set disable-model-invocation without agents/openai.yaml.*: dmi' "$D/cx.err" || { echo "FAIL codex: missing-policy warning for dmi absent"; ok=1; }
mkdir -p "$XSRC/dmi/agents"; printf 'policy:\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1.err" || { echo "FAIL codex: openai.yaml without allow_implicit_invocation false silenced the warning"; ok=1; }
printf 'policy:\n  allow_implicit_invocation: true\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1b.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1b.err" || { echo "FAIL codex: allow_implicit_invocation true silenced the warning"; ok=1; }
printf 'policy:\n  allow_implicit_invocation: "false"\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1c.err"
grep -q 'disable-model-invocation' "$D/cx1c.err" && { echo "FAIL codex: quoted false not accepted as policy"; ok=1; }
printf "policy:\n  allow_implicit_invocation: 'false'\n" > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1e.err"
grep -q 'disable-model-invocation' "$D/cx1e.err" && { echo "FAIL codex: single-quoted false not accepted as policy"; ok=1; }
printf 'policy:\n  allow_implicit_invocation: false#x\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1d.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1d.err" || { echo "FAIL codex: false#x accepted as policy"; ok=1; }
printf 'allow_implicit_invocation: false\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1f.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1f.err" || { echo "FAIL codex: flat top-level allow_implicit_invocation false accepted as policy"; ok=1; }
printf 'policy:\n  other:\n    allow_implicit_invocation: false\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1g.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1g.err" || { echo "FAIL codex: nested allow_implicit_invocation false accepted as policy"; ok=1; }
grep -q 'without agents/openai.yaml' "$D/cx1g.err" && { echo "FAIL codex: present openai.yaml reported as missing"; ok=1; }
printf 'policy:\n  x: 1\nother:\n  allow_implicit_invocation: false\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1h.err"
grep -q 'has no allow_implicit_invocation: false under policy:.*: dmi' "$D/cx1h.err" || { echo "FAIL codex: key under another top-level key accepted as policy"; ok=1; }
printf '"policy": # c\n  # note\n  allow_implicit_invocation: false\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1i.err"
grep -q 'disable-model-invocation' "$D/cx1i.err" && { echo "FAIL codex: quoted policy key with comments not accepted"; ok=1; }
printf "'policy':\r\n  allow_implicit_invocation: false\r\n" > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx1j.err"
grep -q 'disable-model-invocation' "$D/cx1j.err" && { echo "FAIL codex: single-quoted policy key with CRLF not accepted"; ok=1; }
printf 'policy:\n  allow_implicit_invocation: false # keep\n' > "$XSRC/dmi/agents/openai.yaml"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx2.err"
grep -q 'disable-model-invocation' "$D/cx2.err" && { echo "FAIL codex: policy warning still printed with openai.yaml"; ok=1; }
rm "$XAG/worker.md"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>&1
[ -e "$CH/agents/worker.toml" ] && { echo "FAIL codex: toml of a removed source agent was not pruned"; ok=1; }
# root reads a chmod 000 folder, so this case cannot run as root
if [ "$(id -u)" -ne 0 ]; then
  chmod 000 "$XAG"
  HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" >/dev/null 2>"$D/cx3.err"
  chmod 755 "$XAG"
  [ -f "$CH/agents/scout.toml" ] || { echo "FAIL codex: unreadable agents folder pruned managed toml"; ok=1; }
  grep -q 'cannot read' "$D/cx3.err" || { echo "FAIL codex: unreadable agents folder not reported"; ok=1; }
fi
mkdir -p "$D/x3/src/s3" "$D/x3/agents"
printf -- '---\nname: s3\ndescription: t\n---\n' > "$D/x3/src/s3/SKILL.md"
printf -- '---\nname: gone\ndescription: g\n---\nG\n' > "$D/x3/agents/gone.md"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" "$D/x3/src" >/dev/null 2>&1
[ -f "$CH/agents/gone.toml" ] || { echo "FAIL codex: second-source agent not written"; ok=1; }
mv "$D/x3" "$D/x3.unmounted"
HOME="$FH" CODEX_HOME="$CH" node "$S" --target codex "$XSRC" "$D/x3/src" >/dev/null 2>&1
[ -f "$CH/agents/gone.toml" ] || { echo "FAIL codex: a missing source pruned its managed toml"; ok=1; }

# --target=<v> form, and a non-absolute CODEX_HOME falls back to HOME/.codex with a warning
CH2="$D/codexhome2"; X2="$D/x2/src"; mkdir -p "$X2/only"
printf -- '---\nname: only\ndescription: t\n---\n' > "$X2/only/SKILL.md"
HOME="$FH" CODEX_HOME="$CH2" node "$S" "$X2" --target=codex >/dev/null 2>&1
[ "$(readlink "$CH2/skills/only")" = "$X2/only" ] || { echo "FAIL --target=codex form did not link into CODEX_HOME/skills"; ok=1; }
HOME="$D/fakehome2" CODEX_HOME="rel/dir" node "$S" --target codex "$X2" >/dev/null 2>"$D/rel.err"
grep -q 'CODEX_HOME is not absolute' "$D/rel.err" || { echo "FAIL codex: no warning for relative CODEX_HOME"; ok=1; }
[ "$(readlink "$D/fakehome2/.codex/skills/only")" = "$X2/only" ] || { echo "FAIL codex: relative CODEX_HOME did not fall back to HOME/.codex"; ok=1; }

# Unknown target: exit 0, message on stderr
HOME="$FH" node "$S" --target foo "$X2" >/dev/null 2>"$D/unk.err"; rc=$?
[ $rc -eq 0 ] || { echo "FAIL unknown --target exited $rc"; ok=1; }
grep -q 'Unknown --target foo' "$D/unk.err" || { echo "FAIL unknown --target not reported on stderr"; ok=1; }
HOME="$FH" node "$S" "$X2" --target >/dev/null 2>"$D/miss.err"; rc=$?
[ $rc -eq 0 ] || { echo "FAIL --target with no value exited $rc"; ok=1; }
grep -q 'Unknown --target (missing)' "$D/miss.err" || { echo "FAIL --target with no value not reported"; ok=1; }

# Claude mode golden output: captured from the pre-Codex script. Stdout, stderr and links must not change.
r="$D/rA"
mkdir -p "$r/src/alpha" "$r/src/ai-testing-agents" "$r/agents" "$r/cfg/commands" "$r/cfg/skills"
printf -- '---\nname: alpha\n---\n' > "$r/src/alpha/SKILL.md"
printf -- '---\nname: ai-testing-agents\n---\n' > "$r/src/ai-testing-agents/SKILL.md"
printf 'a\n' > "$r/agents/one.md"
ln -s "$r/src/x" "$r/cfg/commands/legacy"
ln -s "$D/fakehome" "$r/cfg/skills/foreign"
HOME="$D/fakehome" CLAUDE_CONFIG_DIR="$r/cfg" node "$S" "$r/src" >"$D/rA.out" 2>"$D/rA.err"
GOLD_OUT='[sync-skills] Migrated: removed 1 legacy symlinks from D/rA/cfg/commands/
[sync-skills] Synced 1 skills (1 new, 0 removed, 0 unchanged, 0 conflicts), 1 agents'
GOLD_LINKS='D/rA/cfg/agents/one.md -> D/rA/agents/one.md
D/rA/cfg/skills/alpha -> D/rA/src/alpha
D/rA/cfg/skills/foreign -> D/fakehome'
[ "$(sed "s#$D#D#g" "$D/rA.out")" = "$GOLD_OUT" ] || { echo "FAIL claude golden: stdout changed: $(cat "$D/rA.out")"; ok=1; }
[ -s "$D/rA.err" ] && { echo "FAIL claude golden: unexpected stderr: $(cat "$D/rA.err")"; ok=1; }
LINKS=$(find "$r/cfg" -type l | while read -r l; do echo "$l -> $(readlink "$l")"; done | sed "s#$D#D#g" | sort)
[ "$LINKS" = "$GOLD_LINKS" ] || { echo "FAIL claude golden: symlink layout changed: $LINKS"; ok=1; }

# Installer: single source, several sources, invalid source, Codex hooks.json. Temp HOME and config dirs only.
I="$(pwd)/scripts/install.sh"; IH="$D/inst-home"; mkdir -p "$IH"
PFX='command -v node >/dev/null || { export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"; [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"; }; '
IA="$D/inst/a"; IB="$D/inst/b"; mkdir -p "$IA/ska" "$IB/skb"
printf -- '---\nname: ska\ndescription: t\n---\n' > "$IA/ska/SKILL.md"
printf -- '---\nname: skb\ndescription: t\n---\n' > "$IB/skb/SKILL.md"
RIA=$(cd "$IA" && pwd -P); RIB=$(cd "$IB" && pwd -P)
# Prints "<count of sync-skills entries> <first such command>" for a hooks file.
SYNCINFO='const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.hooks.SessionStart.flatMap((g)=>g.hooks).filter((h)=>h.command.includes("sync-skills.js"));console.log(e.length+" "+(e[0]?e[0].command:""))'

ICFG="$D/inst-cfg1"; mkdir -p "$ICFG"; echo '{}' > "$ICFG/settings.json"
HOME="$IH" CLAUDE_CONFIG_DIR="$ICFG" bash "$I" "$IA" >/dev/null 2>&1 || { echo "FAIL installer: single source exited non-zero"; ok=1; }
[ "$(node -e "$SYNCINFO" "$ICFG/settings.json")" = "1 ${PFX}node \"$S\" \"$RIA\"" ] || { echo "FAIL installer: single-source command differs: $(node -e "$SYNCINFO" "$ICFG/settings.json")"; ok=1; }
[ "$(readlink "$ICFG/skills/ska")" = "$RIA/ska" ] || { echo "FAIL installer: ska not linked in Claude mode"; ok=1; }

ICFG2="$D/inst-cfg2"; mkdir -p "$ICFG2"; echo '{}' > "$ICFG2/settings.json"
for _ in 1 2; do HOME="$IH" CLAUDE_CONFIG_DIR="$ICFG2" bash "$I" "$IA" "$IB" >/dev/null 2>&1 || { echo "FAIL installer: two sources exited non-zero"; ok=1; }; done
[ "$(node -e "$SYNCINFO" "$ICFG2/settings.json")" = "1 ${PFX}node \"$S\" \"$RIA\" \"$RIB\"" ] || { echo "FAIL installer: two-source command or entry count wrong: $(node -e "$SYNCINFO" "$ICFG2/settings.json")"; ok=1; }
[ -L "$ICFG2/skills/skb" ] || { echo "FAIL installer: skb not linked in Claude mode"; ok=1; }

ICFG3="$D/inst-cfg3"; mkdir -p "$ICFG3"; printf '{"keep":1}\n' > "$ICFG3/settings.json"; cp "$ICFG3/settings.json" "$D/inst3.orig"
HOME="$IH" CLAUDE_CONFIG_DIR="$ICFG3" bash "$I" "$IA" "$D/inst/missing" >/dev/null 2>&1 && { echo "FAIL installer: invalid second source exited 0"; ok=1; }
cmp -s "$ICFG3/settings.json" "$D/inst3.orig" || { echo "FAIL installer: settings.json changed despite an invalid source"; ok=1; }
[ -e "$ICFG3/settings.json.bak" ] && { echo "FAIL installer: backup written despite an invalid source"; ok=1; }

ICH="$D/inst-codex"; ICL="$D/inst-codex-claude"; mkdir -p "$ICH"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"bash x.sh session","timeout":10}]}]}}\n' > "$ICH/hooks.json"
for _ in 1 2; do HOME="$IH" CLAUDE_CONFIG_DIR="$ICL" CODEX_HOME="$ICH" bash "$I" --codex "$IA" "$IB" >/dev/null 2>&1 || { echo "FAIL installer: --codex exited non-zero"; ok=1; }; done
node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));process.exit(c.hooks.SessionStart.flatMap((g)=>g.hooks).some((h)=>h.command==="bash x.sh session"&&h.timeout===10)?0:1)' "$ICH/hooks.json" || { echo "FAIL installer: codex herdr-like entry was lost"; ok=1; }
[ "$(node -e "$SYNCINFO" "$ICH/hooks.json")" = "1 ${PFX}node \"$S\" --target codex \"$RIA\" \"$RIB\"" ] || { echo "FAIL installer: codex command or entry count wrong: $(node -e "$SYNCINFO" "$ICH/hooks.json")"; ok=1; }
node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const e=c.hooks.SessionStart.flatMap((g)=>g.hooks).find((h)=>h.command.includes("sync-skills.js"));process.exit(e.timeout===15&&e.type==="command"?0:1)' "$ICH/hooks.json" || { echo "FAIL installer: codex entry timeout is not 15"; ok=1; }
[ -f "$ICH/hooks.json.bak" ] || { echo "FAIL installer: hooks.json.bak missing"; ok=1; }
[ "$(readlink "$ICH/skills/ska")" = "$RIA/ska" ] && [ "$(readlink "$ICH/skills/skb")" = "$RIB/skb" ] || { echo "FAIL installer: codex skills not linked into CODEX_HOME/skills"; ok=1; }
[ -e "$IH/.codex" ] && { echo "FAIL installer: HOME/.codex created in codex mode"; ok=1; }
[ -e "$IH/.claude" ] && { echo "FAIL installer: HOME/.claude created in codex mode"; ok=1; }
[ -e "$ICL" ] && { echo "FAIL installer: CLAUDE_CONFIG_DIR touched in codex mode"; ok=1; }

ICH2="$D/inst-codex2"
HOME="$IH" CLAUDE_CONFIG_DIR="$ICL" CODEX_HOME="$ICH2" bash "$I" "$IA" --codex >/dev/null 2>&1 || { echo "FAIL installer: --codex with no hooks.json exited non-zero"; ok=1; }
[ "$(node -e "$SYNCINFO" "$ICH2/hooks.json")" = "1 ${PFX}node \"$S\" --target codex \"$RIA\"" ] || { echo "FAIL installer: fresh hooks.json wrong: $(node -e "$SYNCINFO" "$ICH2/hooks.json")"; ok=1; }

# Installed command must find node through nvm when node is off PATH, and must not touch nvm otherwise.
NH="$D/nvm-home"; mkdir -p "$NH/.nvm/fakebin"
# Like real nvm under dash, the stub needs NVM_DIR set by the caller.
printf '[ -n "${NVM_DIR-}" ] || return 1\ntouch "$HOME/sourced"\nPATH="$NVM_DIR/fakebin:$PATH"\n' > "$NH/.nvm/nvm.sh"
printf '#!/bin/sh\necho STUB-NODE\nexit 0\n' > "$NH/.nvm/fakebin/node"; chmod +x "$NH/.nvm/fakebin/node"
NCMD=$(node -e 'const c=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));console.log(c.hooks.SessionStart.flatMap((g)=>g.hooks).find((h)=>h.command.includes("sync-skills.js")).command)' "$ICFG/settings.json")
# A PATH that holds only touch, which the stub nvm.sh needs, so a distro node cannot hide the fallback.
NP="$D/no-node-bin"; mkdir -p "$NP"; ln -s "$(command -v touch)" "$NP/touch"
NOUT=$(env -i HOME="$NH" PATH="$NP" /bin/sh -c "$NCMD" 2>&1)
case "$NOUT" in *STUB-NODE*) ;; *) echo "FAIL installer: command does not fall back to nvm when node is off PATH: $NOUT"; ok=1;; esac
rm -f "$NH/sourced"
env -i HOME="$NH" PATH="$(dirname "$(command -v node)"):/usr/bin:/bin" /bin/sh -c "$NCMD" >/dev/null 2>&1
[ -e "$NH/sourced" ] && { echo "FAIL installer: nvm.sh sourced although node is on PATH"; ok=1; }
# NVM_DIR overrides $HOME/.nvm.
EH="$D/empty-home"; mkdir -p "$EH"
NOUT=$(env -i HOME="$EH" NVM_DIR="$NH/.nvm" PATH="$NP" /bin/sh -c "$NCMD" 2>&1)
case "$NOUT" in *STUB-NODE*) ;; *) echo "FAIL installer: command ignores NVM_DIR: $NOUT"; ok=1;; esac
# No node and no nvm: the hook fails with a plain "node: not found", not an nvm.sh error.
NOUT=$(env -i HOME="$EH" PATH="$NP" /bin/sh -c "$NCMD" 2>&1); NRC=$?
case "$NOUT" in *nvm.sh*) echo "FAIL installer: no-nvm error names nvm.sh: $NOUT"; ok=1;; esac
[ "$NRC" -eq 127 ] || { echo "FAIL installer: no-nvm exit code is $NRC, not 127"; ok=1; }

[ $ok -eq 0 ] && echo "ALL TESTS PASS"
exit $ok
