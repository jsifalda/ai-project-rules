// codex.js — Codex CLI target for sync-skills.js: argv parsing, base dir,
// agent .md -> .toml conversion and the implicit-invocation policy warning.

const fs = require('fs');
const path = require('path');
const os = require('os');

const MARKER = '# managed-by: sync-skills';
const WRITE_TOOLS = ['Edit', 'MultiEdit', 'Write', 'NotebookEdit'];
const POLICY_KEY = /^(policy|"policy"|'policy'):\s*(#.*)?$/;
const POLICY_LINE = /^(\s+)allow_implicit_invocation:\s*(false|"false"|'false')(\s+#.*)?\s*$/;
// The line parser cannot read YAML block scalars, flow lists or block lists (an empty value).
// Skip such an agent instead of writing a wrong one.
const UNPARSED_VALUE = /^(?:[>|[{]|$)/;
const AGENT_KEYS = ['name', 'description', 'tools'];

// Strips --target <v> / --target=<v> from argv. Returns { target, sources } or { error: <v> }.
function parseArgs(argv) {
  let target = 'claude';
  const sources = [];
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--target') target = argv[++i] ?? '(missing)';
    else if (argv[i].startsWith('--target=')) target = argv[i].slice('--target='.length);
    else sources.push(argv[i]);
  }
  if (target !== 'claude' && target !== 'codex') return { error: target };
  return { target, sources };
}

function resolveCodexBase() {
  const env = process.env.CODEX_HOME;
  if (env && path.isAbsolute(env)) return env;
  const base = path.join(os.homedir(), '.codex');
  if (env) {
    console.error(`[sync-skills] WARNING: CODEX_HOME is not absolute (${env}), using ${base}`);
  }
  return base;
}

// Claude: ${CLAUDE_CONFIG_DIR:-~/.claude}. Codex: ${CODEX_HOME:-~/.codex}. Warns on a non-absolute value.
function resolveBase(target) {
  if (target === 'codex') return resolveCodexBase();
  const env = process.env.CLAUDE_CONFIG_DIR;
  if (env && path.isAbsolute(env)) return env;
  const base = path.join(os.homedir(), '.claude');
  if (env) {
    console.error(`[sync-skills] WARNING: CLAUDE_CONFIG_DIR is not absolute (${env}), using ${base}`);
  }
  return base;
}

function unquote(v) {
  const q = v[0];
  return v.length >= 2 && (q === '"' || q === "'") && v[v.length - 1] === q ? v.slice(1, -1) : v;
}

// Simple `key: value` frontmatter between a first `---` line and the next `---` line.
// Indented lines (nested YAML) are ignored. raw keeps each value before unquoting, and ''
// for a bare `key:`. multiline names each key followed by an indented line. No frontmatter -> whole text is the body.
function splitFrontmatter(text) {
  const lines = text.split(/\r?\n/);
  const end = lines[0] === '---' ? lines.findIndex((l, i) => i > 0 && l.trimEnd() === '---') : -1;
  if (end === -1) return { meta: {}, raw: {}, multiline: new Set(), body: text.trim() };
  const meta = {};
  const raw = {};
  const multiline = new Set();
  let lastKey = null;
  for (const line of lines.slice(1, end)) {
    if (line.trim() === '') continue; // A blank line can sit inside a multi-line value
    if (/^\s/.test(line)) {
      if (lastKey !== null && line.trim() !== '') multiline.add(lastKey);
      continue;
    }
    const m = line.match(/^([^:]+):(?: (.*))?$/);
    lastKey = m ? m[1].trim() : null;
    if (!m) continue;
    raw[lastKey] = (m[2] ?? '').trim();
    meta[lastKey] = unquote(raw[lastKey]);
  }
  return { meta, raw, multiline, body: lines.slice(end + 1).join('\n').trim() };
}

// JSON.stringify output is a valid TOML basic string, except a raw DEL, which TOML forbids.
const tomlStr = (s) => JSON.stringify(s).replace(/\x7f/g, '\\u007f');

function toToml(stem, text) {
  const { meta, body } = splitFrontmatter(text);
  const lines = [MARKER, `name = ${tomlStr(meta.name || stem)}`, `description = ${tomlStr(meta.description || '')}`];
  const tools = meta.tools === undefined ? null : meta.tools.split(',').map((t) => t.trim());
  if (tools && !tools.some((t) => WRITE_TOOLS.includes(t))) lines.push('sandbox_mode = "read-only"');
  lines.push(`developer_instructions = ${tomlStr(body)}`);
  return lines.join('\n') + '\n';
}

const firstLine = (text) => text.split(/\r?\n/, 1)[0];

// Same agents folder as the Claude syncAgents(). First source wins on a duplicate file name.
// complete is false when a source is missing or its agents folder cannot be read, so the caller must not prune.
function collectAgents(sources) {
  const agentMap = new Map(); // file name -> source file path
  let complete = true;
  for (const source of sources) {
    const dir = path.join(path.dirname(source), 'agents');
    let entries;
    if (!fs.existsSync(source)) complete = false; // An unmounted source must not prune its agents
    try {
      entries = fs.readdirSync(dir, { withFileTypes: true });
    } catch (err) {
      if (err.code !== 'ENOENT') {
        console.error(`[sync-skills] WARNING: cannot read ${dir}: ${err.message}`);
        complete = false;
      }
      continue;
    }
    for (const entry of entries) {
      if (!entry.isFile() || entry.name.startsWith('.') || !entry.name.endsWith('.md')) continue;
      const filePath = path.join(dir, entry.name);
      if (agentMap.has(entry.name)) {
        console.error(
          `[sync-skills] CONFLICT: agent "${entry.name}" exists in both sources. Using: ${agentMap.get(entry.name)} (skipping: ${filePath})`
        );
      } else {
        agentMap.set(entry.name, filePath);
      }
    }
  }
  return { agentMap, complete };
}

function writeAgent(filePath, stem, agentsDir) {
  const out = path.join(agentsDir, `${stem}.toml`);
  const text = fs.readFileSync(filePath, 'utf8');
  const { meta, raw, multiline } = splitFrontmatter(text);
  const opensQuote = (v) => /^["']/.test(v) && unquote(v) === v;
  const bad = AGENT_KEYS.find(
    (k) => raw[k] !== undefined && (UNPARSED_VALUE.test(raw[k]) || multiline.has(k) || opensQuote(raw[k]))
  );
  if (!meta.description || bad) {
    const why = bad ? `"${bad}" is not a one-line value` : 'no description';
    console.error(`[sync-skills] WARNING: agent ${stem} skipped for Codex, ${why}`);
    return false;
  }
  const content = toToml(stem, text);
  let current = null;
  try {
    current = fs.readFileSync(out, 'utf8');
  } catch (err) {
    if (err.code !== 'ENOENT') throw err;
  }
  if (current !== null) {
    if (firstLine(current) !== MARKER) {
      console.error(`[sync-skills] WARNING: ${out} exists and is not managed, skipping`);
      return true;
    }
    if (current === content) return true;
  }
  fs.mkdirSync(agentsDir, { recursive: true });
  fs.writeFileSync(out, content);
  return true;
}

function pruneAgents(agentsDir, stems) {
  let files;
  try {
    files = fs.readdirSync(agentsDir);
  } catch (err) {
    if (err.code !== 'ENOENT') console.error(`[sync-skills] WARNING: cannot read ${agentsDir}: ${err.message}`);
    return;
  }
  for (const f of files) {
    if (!f.endsWith('.toml') || stems.has(f.slice(0, -'.toml'.length))) continue;
    const full = path.join(agentsDir, f);
    try {
      if (!fs.lstatSync(full).isFile()) continue;
      if (firstLine(fs.readFileSync(full, 'utf8')) === MARKER) fs.unlinkSync(full);
    } catch (err) {
      console.error(`[sync-skills] WARNING: failed to prune agent ${f}: ${err.message}`);
    }
  }
}

// Converts each source agents/*.md into <agentsDir>/<stem>.toml. Returns the agent count.
function syncCodexAgents(sources, agentsDir) {
  const { agentMap, complete } = collectAgents(sources);
  const stems = new Set();
  for (const [file, filePath] of agentMap) {
    const stem = file.slice(0, -'.md'.length);
    stems.add(stem);
    try {
      // A skipped agent leaves the keep set, so the prune removes its old managed .toml.
      if (writeAgent(filePath, stem, agentsDir) === false) stems.delete(stem);
    } catch (err) {
      console.error(`[sync-skills] WARNING: failed to write agent ${stem}: ${err.message}`);
    }
  }
  if (complete) pruneAgents(agentsDir, stems);
  return stems.size;
}

// 'missing' (no file), 'ok' (allow_implicit_invocation: false is a direct child of a
// top-level policy: key) or 'no-policy'. A flat or deeper key does not count, Codex ignores it.
// Block style only: a flow mapping such as `policy: {...}` reads as 'no-policy'.
function policyState(file) {
  let text;
  try {
    text = fs.readFileSync(file, 'utf8');
  } catch (err) {
    if (err.code !== 'ENOENT') throw err;
    return 'missing';
  }
  let inPolicy = false;
  let childIndent = null;
  for (const line of text.split(/\r?\n/)) {
    if (line.trim() === '' || /^\s*#/.test(line)) continue;
    if (!/^\s/.test(line)) {
      inPolicy = POLICY_KEY.test(line);
      childIndent = null;
      continue;
    }
    if (!inPolicy) continue;
    const indent = line.match(/^\s*/)[0].length;
    if (childIndent === null) childIndent = indent; // The first child sets the indent of the mapping
    const m = line.match(POLICY_LINE);
    if (m && m[1].length === childIndent) return 'ok';
  }
  return 'no-policy';
}

// skillMap: name -> absolute source skill dir.
function warnMissingPolicy(skillMap) {
  const missing = [];
  const noPolicy = [];
  for (const [name, dir] of skillMap) {
    try {
      const { meta } = splitFrontmatter(fs.readFileSync(path.join(dir, 'SKILL.md'), 'utf8'));
      if (meta['disable-model-invocation'] !== 'true') continue;
      const state = policyState(path.join(dir, 'agents', 'openai.yaml'));
      if (state === 'missing') missing.push(name);
      else if (state === 'no-policy') noPolicy.push(name);
    } catch (err) {
      console.error(`[sync-skills] WARNING: cannot read SKILL.md of ${name}: ${err.message}`);
    }
  }
  const suffixFor = (names) => `so Codex can invoke them implicitly: ${[...names].sort().join(', ')}`;
  if (missing.length > 0) {
    console.error(
      `[sync-skills] WARNING: ${missing.length} skill(s) set disable-model-invocation without agents/openai.yaml, ${suffixFor(missing)}`
    );
  }
  if (noPolicy.length > 0) {
    console.error(
      `[sync-skills] WARNING: ${noPolicy.length} skill(s) set disable-model-invocation, but agents/openai.yaml has no allow_implicit_invocation: false under policy:, ${suffixFor(noPolicy)}`
    );
  }
}

module.exports = { parseArgs, resolveBase, syncCodexAgents, warnMissingPolicy };
