# Sync hook finds node through nvm

- The installer now writes the skills sync hook with a prefix that loads nvm when `node` is not on PATH.
- Why: the hook runs under `/bin/sh` with the agent's PATH. An agent started without nvm on PATH, such as Codex, failed with `node: command not found`.
- Tests cover the nvm fallback, the `NVM_DIR` override, and no nvm load when `node` is already on PATH.
