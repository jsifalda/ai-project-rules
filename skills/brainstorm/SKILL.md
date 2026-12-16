---
name: brainstorm
description: Generate many distinct ideas for any problem, then shortlist the best. Use for brainstorm, ideas for, ideate, what could I do about X, explore options. Do NOT use to judge one idea (use council) or attack a plan (use grill-me).
metadata:
  version: "1.3"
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
4. Critique and re-rank.
   - Check that each top-3 idea is the kind of output the request asks for.
   - Check timing against today's date, each deadline in the request, holidays and working days left.
   - Raise the effort score of an idea that needs other people, an approval or design work.
   - Move a point that applies to every idea out of the ranking. Fold it into step 5 as a rule, and show that rule as one line with the change lines.
   - Check whether the audience splits into groups that one format serves badly.
   - Name the gaps: missing numbers, sensitive details, and anything an idea needs that the input does not hold.
   - Label each score an estimate unless a tool measured it.
   - Re-rank. Show each change as one line: `❌` for a dropped idea or `⚠️` for a changed one, what failed → what changes. No change → say why in one line.
   - An idea moves up into the top 3 → run the same checks on it, then re-rank again. Repeat until each top-3 idea passed the checks.
   - Show the revised top 3 in the step 3 format.
5. Give one next step under 1 hour for the top idea of the revised top 3. Apply and name each rule step 4 folded in.

## Rules

- Never stop for a confirmation. Run every step in one reply.
- No filtering during step 1.
- Each idea gets a name and one specific sentence.
- No technique jargon in the output, lens names included.
- Explain your reasoning for the scores and the top 3.
