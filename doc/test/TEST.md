# TEST.md

**29 tests** owned by this repo. base ships its own smoke tests under `.base/` and runs them in the same build.

## test/bats/smoke/devel-test/agent_env.bats

### AI tools (5)

| Test | Description |
|------|-------------|
| `claude command is available` | Claude CLI installed |
| `gemini command is available` | Gemini CLI installed |
| `codex command is available` | Codex CLI installed |
| `node is available` | Node.js runtime |
| `npm is available` | npm package manager |

### Dev tools (12)

| Test | Description |
|------|-------------|
| `git is available` | Version control |
| `python3 is available` | Python interpreter |
| `make is available` | Build tool |
| `cmake is available` | Build system generator |
| `g++ is available` | C++ compiler |
| `curl is available` | HTTP client |
| `wget is available` | HTTP client |
| `jq is available` | JSON processor |
| `rg (ripgrep) is available` | Fast search tool |
| `tree is available` | Directory listing |
| `docker is available` | Container runtime |
| `gpg is available` | Encryption tool |

### System (8)

| Test | Description |
|------|-------------|
| `user is not root` | Non-root user |
| `user can sudo` | Sudo access |
| `timezone is Asia/Taipei` | Timezone setting |
| `LANG is en_US.UTF-8` | Locale setting |
| `work directory exists` | Work dir present |
| `work directory is writable` | Work dir permissions |
| `entrypoint.sh exists` | Entrypoint script present |
| `encrypt_env.sh is in PATH` | Encryption helper in PATH |

### Excluded tools (4)

| Test | Description |
|------|-------------|
| `tmux is NOT installed` | Agent containers exclude tmux |
| `vim is NOT installed` | Agent containers exclude vim |
| `fzf is NOT installed` | Agent containers exclude fzf |
| `terminator is NOT installed` | Agent containers exclude terminator |
