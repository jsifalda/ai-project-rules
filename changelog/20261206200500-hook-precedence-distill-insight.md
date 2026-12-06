# Hooks only on request: precedence and distill-insight

- coding.md: the workflow-gap line now says a hook or wrapper needs the user's ask, even when a deterministic check would catch the gap.
- distill-insight: drop "hook" from the deterministic options it proposes first, and bump it to 1.4.
- Why: both places still let an agent pick a hook for a repeated correction, which contradicts the new rule.
