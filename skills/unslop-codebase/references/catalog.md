# Slop catalog

## Contents

- [How to use](#how-to-use)
- [test-cannot-fail](#test-cannot-fail)
- [duplicate-test](#duplicate-test)
- [no-op-wrapper](#no-op-wrapper)
- [comment-restates-code](#comment-restates-code)
- [dead-legacy](#dead-legacy)
- [impossible-case](#impossible-case)
- [duplicate-logic](#duplicate-logic)
- [dead-code](#dead-code)
- [speculative-config](#speculative-config)
- [error-masking](#error-masking)
- [Search terms for the refresh](#search-terms-for-the-refresh)

## How to use

- Match on evidence. Name the file, the line and the check that proved it. A resemblance to an example is not evidence.
- Accept zero findings as a valid result.
- Let one true **Not slop when** line beat any match.
- Judge the code, never who wrote it.
- Give each finding one key. Old path kept beside a new one → `dead-legacy`. Guard that cannot fire → `impossible-case`. Real failure hidden → `error-masking`.
- Found a type not listed here → make a new key and put a one-line definition in the claim.

## test-cannot-fail

- **What** A test that stays green when the code under test is wrong.
- **Example** Own illustration. The constant shape is adapted from scanaislop.
  ```python
  def test_a(): apply_discount(cart, "SPRING10")                   # no assertion
  def test_b(): apply_discount(cart, "SPRING10"); assert True      # asserts a constant
  def test_c(): repo.get.return_value = 7; assert repo.get() == 7  # asserts the mock it just set
  def test_d(): assert total(cart) == total(cart)                  # code under test makes the expected value
  def test_e():
      try: assert total(cart) == 90
      except Exception: pass                                       # swallows the failure
  ```
- **Spot it** Name one wrong result that would turn the test red. None exists → match.
- **Spot it** Trace the expected value. It comes from the code under test, a copy of its formula, or a mock's own return value → match.
- **Spot it** Look for a catch, an early return, a skip or a missing `await` between the call and the assertion.
- **Not slop when** Not crashing is the check: a smoke, fuzz, compile-only or expected-panic test, or an `unwrap` that fails the test.
- **Not slop when** A called helper, fixture or framework hook holds the assertion.
- **Not slop when** The call to the mock is the contract, such as "charge the card once".
- **Source** [scanaislop, vendor](https://scanaislop.com/patterns/tautological-test/), [SpecStory on recomputed values, vendor](https://specstory.com/learning/test-quality/test-oracle), [slopguard on delegated assertions](https://github.com/ThomasTartrau/slopguard). [Agent test patches: 80.2% have a weak or no explicit oracle, by regex](https://arxiv.org/abs/2606.18168). [Agents add mocks in 36% of test commits, others in 26%](https://arxiv.org/abs/2602.00409).

## duplicate-test

- **What** A test that proves the same claim, through the same branch, as another test.
- **Example** Own illustration. A public case: [a review passed about 50 tests later found duplicated or redundant](https://github.com/shinpr/claude-code-workflows/pull/191).
  ```python
  def test_rejects_unknown_role():  assert validate("ghost") == INVALID
  def test_rejects_another_role():  assert validate("wizard") == INVALID   # same guard, same branch
  def test_validate_returns_invalid_for_bad_role():  assert validate("x") == INVALID
  ```
- **Spot it** Compare two tests that differ only in an input value. The code never branches on that difference → match.
- **Spot it** Search other test files and layers for the same request and the same assertion.
- **Spot it** Name a bug that only this test catches. None exists → match.
- **Not slop when** It is a regression test for a known bug, or it pins a boundary value.
- **Not slop when** Each layer can break alone, such as a unit rule and the route that must apply it.
- **Not slop when** Each case guards its own entry point, such as an access check per endpoint.
- **Source** [daily.dev, "Same branch is not a new test", blog](https://daily.dev/posts/reducing-redundant-test-bloat-generated-by-ai-coding-agents-3y4ecbega). [Unrequested tests were the largest label, 32.7%, on extra code in oversized agent patches, preprint](https://arxiv.org/html/2612.04613).

## no-op-wrapper

- **What** A function, class or interface that only forwards to another and adds nothing.
- **Example** Adapted from scanaislop.
  ```ts
  export function getUser(id: string) {
    return userService.getUser(id)
  }
  ```
- **Spot it** Inline it in your head. Every caller reads the same or better → match.
- **Spot it** Look for one caller, one implementation, or a factory that builds one type.
- **Spot it** Check that arguments, return value, errors, logging and types all pass through unchanged.
- **Not slop when** It is public API, or a documented seam that several callers rely on.
- **Not slop when** It isolates a third-party library, breaks an import cycle, or gives a real test a place to inject.
- **Not slop when** It has one caller but does real work. A named step is a style choice.
- **Not slop when** A framework needs that exact signature, or the wrapper binds a receiver or an argument.
- **Source** [scanaislop thin wrapper, vendor](https://scanaislop.com/patterns/thin-wrapper/), [one-implementation interfaces and single-product factories, blog](https://dev.to/kirankunapuli/the-22-patterns-of-ai-code-slop-and-how-to-delete-13de), [slopguard `no-single-impl-trait`](https://github.com/ThomasTartrau/slopguard).

## comment-restates-code

- **What** A comment that repeats the next line, the signature, or the story of the edit.
- **Example** First comment adapted from scanaislop, the others are own illustrations.
  ```ts
  // Get the user's name
  const name = user.name
  // Now uses the new parser, as requested
  const doc = parse(input)
  /** Saves the order. @param order The order */
  function saveOrder(order: Order) {}
  ```
- **Spot it** Delete the comment in your head. No reader loses a fact → match.
- **Spot it** Look for edit words: "now", "new", "updated", "removed", "as requested", "previously".
- **Not slop when** It gives a why, a unit, an external constraint, or a trap for the next editor.
- **Not slop when** It is a tooling directive, a licence header, or a doc block that a generator or linter requires.
- **Not slop when** It documents public API behavior the signature cannot show, such as errors or side effects.
- **Source** [scanaislop trivial comment, vendor](https://scanaislop.com/patterns/trivial-comment/), [scanaislop meta comment, vendor](https://scanaislop.com/patterns/), [Sailop tell 1, vendor](https://sailop.com/blog/ai-generated-code-tells-23-signs-2026). [Redundant comments recur in LLM code, preprint](https://arxiv.org/abs/2605.13280).

## dead-legacy

- **What** A shim, alias, old-format reader or parallel old path that protects no real user or stored data.
- **Example** Own illustration. A public case: [agents added shims between parts that ship as one version, and for fields the same PR had just introduced](https://github.com/spikonado/sprocket/pull/693).
  ```ts
  const theme = raw.theme ?? raw.colorTheme   // no release ever wrote colorTheme
  /** @deprecated use loadSettings */
  export const readSettings = loadSettings    // no caller left
  ```
- **Spot it** Search history and release tags for the old name or format. It never shipped → match.
- **Spot it** Search for whatever still writes the old format or calls the old name. Nothing does → match.
- **Spot it** Look for `legacy`, `compat`, `deprecated`, `v1`, `old`, and re-exports of moved names. Then prove it with the checks above.
- **Not slop when** Stored rows, files, queued messages or installed clients can still carry the old shape.
- **Not slop when** The package is published, or old and new versions overlap during a rolling deploy.
- **Not slop when** The shim names a removal condition that is not met yet.
- **Source** [Anthropic docs, "Don't use feature flags or backwards-compatibility shims when you can just change the code"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5). User reports: [shims return after the user forbids them](https://github.com/anthropics/claude-code/issues/2488), [migrations and dual paths before a first release](https://github.com/anthropics/claude-code/issues/112387).

## impossible-case

- **What** A check, branch or fallback for a state that types, callers or the framework already rule out.
- **Example** Adapted from Sailop.
  ```tsx
  function UserCard({ user }: { user: User }) {  // required, name is not nullable
    if (!user) return null
    if (!user.name) return null
    return <h2>{user.name}</h2>
  }
  ```
- **Spot it** Follow every caller back to where the value enters. Each one guarantees it → match.
- **Spot it** Look for the same check repeated in several layers below the boundary that already validates.
- **Spot it** Look for a `try` around code that cannot throw.
- **Not slop when** The value crosses a trust boundary: user input, network, file, environment, or parsed data cast to a type.
- **Not slop when** It fails loudly, such as an exhaustive `default` or an invariant assertion.
- **Not slop when** Untyped or outside callers can reach it, or concurrent code can change the value.
- **Not slop when** The check separates `0`, `false` or an empty string from a missing value.
- **Source** [Sailop tells 2 and 3, vendor](https://sailop.com/blog/ai-generated-code-tells-23-signs-2026), [Anthropic docs, "Only validate at system boundaries"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices). [Overly defensive code in 20 to 30% of bloated agent patches, preprint](https://arxiv.org/html/2608.12355).

## duplicate-logic

- **What** New code that does what a helper in the repo, its dependencies or the standard library already does.
- **Example** Adapted from Sailop. The same month format is written again in a second file.
  ```ts
  // file A
  const a = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`
  // file B
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const b = `${date.getFullYear()}-${month}`
  ```
- **Spot it** Search by behavior, not by name: the same literals, regex, error text, field names or library calls.
- **Spot it** Read the shared, utils and lib folders before you call a helper new.
- **Spot it** Compare the copies line by line. They differ → report the difference, because one may hold a bug.
- **Not slop when** The copies match today but change for different reasons or owners.
- **Not slop when** Sharing would couple services, packages or layers that are kept apart on purpose.
- **Not slop when** It is generated or vendored code, or test setup repeated so each test reads alone.
- **Source** [Agent PRs score 0.2867 on redundancy, human PRs 0.1532](https://arxiv.org/html/2601.21276). [50.8% of agent task chains re-implement logic by turn 5, preprint](https://arxiv.org/abs/2609.35357). [Copied lines rose from 8.3% in 2021 to 12.3% in 2024, vendor](https://www.gitclear.com/ai_assistant_code_quality_2025_research). Counterpoint: [causal studies find a small, inconsistent effect, vendor](https://www.ultracite.ai/research/dead-code).

## dead-code

- **What** Code that nothing runs or reads: unreachable lines, unused symbols, leftovers of a dropped attempt.
- **Example** Adapted from scanaislop.
  ```ts
  if (order.cancelled) {
    return 'cancelled'
    log.info('cancelled order seen')  // never runs
  }
  ```
- **Spot it** Search the whole repo for the name, also as a string, in config, templates, build files and docs.
- **Spot it** Look for lines after `return`, `throw`, `break` or `continue`, and for constant conditions.
- **Spot it** Ask why a computed value is unused. It should have been used → report a bug, not slop.
- **Not slop when** It is loaded by name: reflection, dynamic import, plugin registry, dependency injection, route or migration discovery.
- **Not slop when** It is an exported public API, or an interface or framework hook requires it.
- **Not slop when** The only caller is a script, a job, a build tag or another platform.
- **Source** [scanaislop unreachable code, vendor](https://scanaislop.com/patterns/unreachable-code/), [abandoned edits stay in agent patches, preprint](https://arxiv.org/abs/2607.18161), [dead, unused or redundant code is 14.83 to 42.74% of the smells per model, vendor preprint](https://arxiv.org/html/2508.14727). Limits: [Vulture can flag implicitly called code](https://github.com/jendrikseipp/vulture), [agents deleted an unused value and kept the bug it marked, vendor](https://www.ultracite.ai/research/dead-code).

## speculative-config

- **What** An option, flag, parameter or environment variable that nothing sets and nobody asked for.
- **Example** Adapted from [a public PR that removed knobs nothing set](https://github.com/HybridAIOne/hybridclaw/pull/1889). That page does not say who added them.
  ```ts
  this.epsilon =
    options?.epsilon ||
    parsePositiveNumber(process.env.APP_ANOMALY_EPSILON, DEFAULT_EPSILON)  // never set, never documented
  ```
- **Spot it** Search for a setter in code, tests, scripts, CI, deploy files, example env files and docs. None exists → match.
- **Spot it** Look for a parameter to which every caller passes the same value, or none.
- **Spot it** Look for a flag with one value everywhere, and the branch it keeps off.
- **Not slop when** It is a documented option, or a public API parameter.
- **Not slop when** A script, test, CLI flag or deploy file sets it. The value may live outside the repo → say so in the claim.
- **Not slop when** It is an operational switch: a kill switch, a timeout, a limit, or a value that differs per environment.
- **Source** [Anthropic docs, models "building in flexibility that wasn't requested"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices), [unneeded options as an over-engineering label, preprint](https://arxiv.org/html/2608.12355). Keep rule: [a knob stays if a script, test, site page, instrument or CLI flag sets it](https://github.com/terranvigil/yah264/pull/2).

## error-masking

- **What** A handler or default that turns a real failure into a normal-looking result.
- **Example** Adapted from scanaislop.
  ```ts
  try {
    return await payments.charge(order.total, order.customerId)
  } catch {
    return { ok: true }
  }
  ```
- **Spot it** Ask if the caller can tell failure from success. It cannot → match.
- **Spot it** Look for a catch that is empty, only logs, or returns `null`, `0`, `[]` or a success shape.
- **Spot it** Compare the handler with the documented errors. A narrowed handler that still returns the fallback hides the same bug.
- **Spot it** Look for defaults on required values, such as `?? 0` on a missing amount.
- **Not slop when** The failure is expected and maps to a documented result, such as "no config file → defaults".
- **Not slop when** The work is best effort by design, such as metrics, cache or cleanup, and the error is still logged.
- **Not slop when** It is a top-level boundary that reports the error, or the caller gets the error in the result.
- **Source** [scanaislop hidden fallback, vendor](https://scanaislop.com/patterns/hidden-fallback/), [scanaislop silent recovery, vendor](https://scanaislop.com/patterns/silent-recovery/), [Sailop tell 16, vendor](https://sailop.com/blog/ai-generated-code-tells-23-signs-2026). [Agents left the documented exception swallowed in 9.7 to 51.5% of real-code traps, preprint](https://arxiv.org/abs/2612.02421).

## Search terms for the refresh

- `AI generated code slop patterns examples`
- `coding agent keeps adding backwards compatibility shims fallbacks`
- `LLM generated tests weak oracle tautological assertion empirical study`
- `coding agent pull requests redundancy reuse existing code study`
- `AI coding agent over-engineering unrequested options defensive code`
- `pull request remove unused env knobs dead code agent generated`
