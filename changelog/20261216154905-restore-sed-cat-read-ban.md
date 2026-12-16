# Restore the sed and cat read ban in READING FILES

- Added "never `sed` or `cat`" to the first READING FILES line in `rules/general.md`.
- Why: an Edit failed after a Bash-only read 7 times in 4 sessions, and 3 sessions resent the same call. The permission check that PR #279 relied on does not catch this.
- Shortened the caller rule to offset the added text, per the authoring budget rule.
