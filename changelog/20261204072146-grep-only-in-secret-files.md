# Print only grep-matched lines from rc and service config files

- Changed the secrets line in `rules/general.md`: in rc or service config files, print only `grep` matches, with no context lines, never a range or a `Read`.
- Why: an agent printed a line range of a shell rc file for context, and the range held secret values. The old line banned the print but gave no step to prevent it. A deny filter on secret-looking names also misses credentials inside values such as connection URLs, so the rule allows only matched lines.
