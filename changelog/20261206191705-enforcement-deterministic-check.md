# coding.md: deterministic checks, instructions before hooks

- Enforcement now names any deterministic check, not hooks, when one can catch the correction.
- New line: prefer fixing an agent workflow gap in its skill or instructions over a runtime check, such as a hook or wrapper, and add one only when the user asks.
- Why: a hook adds compute on every tool call, and most agent workflow gaps close with an instruction or skill change.
