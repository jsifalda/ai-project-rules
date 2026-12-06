---
name: brainstorm
description: Generate many distinct ideas for any problem, then shortlist the best. Use when the user says brainstorm, ideas for, ideate, what could I do about X, or explore options. Do NOT use to judge one idea (use council-v2), attack a plan (use grill-me), or plan execution (use goal-breakdown).
metadata:
  version: "1.1"
---

# Brainstorm

0. Rephrase.
   - Take the text sent with the skill invocation as the problem. No text sent → use the user's latest request in the conversation, and list that as an assumption.
   - Settle each fact you can from the conversation, a named file or a named link before you assume it.
   - The request has more than one reading, and the readings give different ideas → pick the most likely. List it as an assumption, and name the readings you did not pick.
   - Say in one line: "Running /rephrase to restate what you want to brainstorm."
   - Then invoke the `rephrase` skill. Pass it that text unchanged, the reading you picked, and the conversation as context.
   - If the skill is not available, restate in your own words the user's goal and the problem they are trying to solve.
   - After that, restate it as one "How might we..." question.
   - Write one `Assumptions:` list after that question, in place of the list `rephrase` ends with. Merge its items and yours, each once. Both empty → write `Assumptions: none`.
   - Add one line: "Correct any assumption and I re-run from step 0."
   - Go on to step 1 in the same reply.
1. Diverge. Generate 5 ideas per lens below. No judging.
   - Inversion: how would we make this worse? Flip each answer.
   - Analogy: how does another industry solve this?
   - Constraint: what if we had 1 day, zero money, or 10x budget?
2. Mark the obvious ideas. Replace each with a stranger one.
   - An obvious idea is one the user would list without help.
3. Converge.
   - Score each idea on impact (1-5) and effort (1 = easy, 5 = hard).
   - Rank by high impact, then low effort.
   - Show the top 3 with one line each: what it is, why it might work, the riskiest assumption.
4. Give one next step under 1 hour for the top idea.

## Rules

- Never stop for a confirmation. Run every step in one reply.
- No filtering during step 1.
- Each idea gets a name and one specific sentence.
- No technique jargon in the output, lens names included.
- Explain your reasoning for the scores and the top 3.
