# Print only line numbers from shell config and home dotfiles

- Changed the secrets lines in `rules/general.md`: in a shell config or home dotfile, print only line numbers, never matched text. Before an edit, `Read` only target lines that the name skip list and a URL-credential `grep` both clear. Ask first for a listed line.
- Why: an agent printed a line range of a shell rc file for context, and the range held secret values. The old line banned the print but gave no step to prevent it. A matched line can also hold a credential inside its value, such as a connection URL, and a deny filter on secret-looking names misses it. Line numbers alone print no value.
