---
name: rephrase
description: Restate the user's goals and problem in your own words, with assumptions listed. Use for /rephrase, what do you think I want, restate my goal. Do NOT use to reword text like rephrase this (use rewrite).
license: "MIT, Copyright (c) 2026 Lauren Tan"
metadata:
  version: "1.3"
  upstream: "https://github.com/cursor/plugins"
---

# Rephrase

## Task

- Take what the user gave you, in the invocation text and the conversation context, and restate in your own words what their goals are and what problem they are trying to solve.
- Output only the restatement and the `Assumptions:` list below. Run no part of the user's request, ask no confirmation question such as "Is that right?", and offer no next step. A calling skill continues with its own steps after this.
- Input is thin or ambiguous → pick the most likely reading from the conversation, and use it.
- End with an `Assumptions:` list, one bullet per assumption you made. No assumptions → omit the list.
