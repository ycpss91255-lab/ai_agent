# Changelog

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- With herdr enabled, shell-launched Claude Code, Codex and agy report activity and release their pane on exit. Claude Code and Codex also report approval requests. Shell launches keep herdr variables and existing sudo access. Direct launches retain native detection (#148).
- `just run "cd ~/projects/my-project && claude -r"` runs a Bash command in the container. With herdr enabled, the first recognized CLI supplies the host process name (#149).

### Fixed

- With the whole home mounted, Bash startup files can no longer put host CLIs ahead of the image wrappers or redirect Docker away from the inner daemon or selected host socket (#146).

- `just setup memory separate` warns when custom sources or extra mounts keep directories outside separate memory. The four READMEs cover these exceptions, host login selection, conversation history, profile overrides, archive updates and safe cleanup (#144).

## [v3.0.0]

One container runs Claude Code, OpenAI Codex and Antigravity CLI with the host's memory, settings and logins. The repository now builds on [base](https://github.com/ycpss91255-lab/base) v0.43.0-rc9.

### Breaking changes

- **The default container has broad host access.** The host's `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents` and `~/.config/gh` are mounted read-write, and the container is privileged. v2.0.0 copied the logins and kept everything else in a data directory (#72).
- **The default storage location changed.** v2.0.0 kept their conversations in `DATA_DIR`, by default `./data/`. They are not imported, and nothing deletes them. `./data/` now holds copies of `~/.claude.json` and `~/.gitconfig`, plus `memory/`, `login/`, `profile/` and optional settings for mounts, home, herdr, sessions, host mode and `docker-data`. The latter records a path. Docker stores the data in the selected directory.
- **Gemini CLI is replaced by Antigravity CLI (`agy`)** (#71).
- **Commands run through `just`.** `build.sh`, `run.sh`, `exec.sh` and `stop.sh` are no longer in the repository root.
- **Settings moved** from `.env` to `setup.toml` and `setup.local.toml`. `WS_PATH`, `DATA_DIR` and `*_HOST_DIR` in `.env` are ignored.
- **The container is renamed** from `ai_agent` to `<project>-devel-1`. Use `just docker exec`, not `docker exec ai_agent`.
- **Several instances** use `just setup profile NAME DIR` and `just in NAME` instead of `docker compose -p` (#113).
- **Embedding with `git subtree`** is no longer documented or tested.
- **The GPU variant `devel-gpu` is gone** (#74).
- **x86_64 only**, because `agy` is pinned to that build.
- **API keys in `.env.gpg` do not reach the CLIs.** Log in on the host instead.

### Upgrade from v2.0.0

1. Save any inner Docker images and volumes you still need, then stop the old container with `./stop.sh`.
2. Make a new clone and follow the [Quick start](https://github.com/ycpss91255-lab/ai_agent#quick-start) through the build. Use `just setup workspace DIR` for the old `WS_PATH`. For a private directory, [set up the shell](https://github.com/ycpss91255-lab/ai_agent#one-private-directory) before installing `just`.
3. Before the first run, choose where to log in. For shared memory, log in on the host. To use another account, run `just setup memory login` for separate credentials or `just setup memory separate` for separate credentials and history, then log in inside the container.
4. Copy what you still need from the old data directory by hand.

| v2.0.0 | v3.0.0 |
| --- | --- |
| `./build.sh` | `just docker build` |
| `./run.sh`, then a CLI in the shell | `just run claude`, `just run codex` or `just run agy`; the container keeps running |
| `./run.sh` for a shell that removes the container on exit | `just docker run` |
| `./exec.sh` | `just run shell` |
| `./stop.sh` | `just docker stop` |

### Upgrade from an earlier v3.0.0 release candidate

Run `git pull` or extract the archive over the checkout, keeping `setup.local.toml` and `data/`. Save any inner Docker data you need before removing containers. Enabling `docker-data` does not migrate existing images or volumes. Run `just docker build`, then `just docker stop` and `just in NAME stop` for each active profile. The next launch uses the rebuilt image. Existing settings remain in effect. A five-second readiness warning can indicate an old image. Use a different Docker data directory for each checkout and Docker daemon.

No extra setup is needed for rc4. Only the GitHub CLI mount added after rc4 is eligible for automatic setup. Removed mounts stay removed. Custom memory sources trigger a hint without importing host credentials. Workspace, memory, profile and host mode setup also handle older lists. Shared memory and login-only separation use the host’s GitHub login. Separate memory uses `data/memory/gh` and requires its own GitHub login. Custom sources and extra mounts stay in place. To exclude the new GitHub CLI mount, remove its `[[volumes]]` entry and put its target on a separate line in the local file, for example `# omit-mount /home/${USER_NAME}/.config/gh` (#123).

### Added

- Use `just setup profile NAME DIR` and `just in NAME` for independent workspaces sharing one image. Existing profiles keep their memory mode unless you select another (#113).
- `just setup docker-data DIR` and `just in NAME docker-data DIR` keep inner Docker images, build cache and volumes across container recreation. Each instance locks its own directory and checks overlay2 before use. Stop it before using `clean DIR` to delete its data (#137).
- Keep host files in one private directory with `source script/local/one-directory.sh ..`. Inspect settings and bind mounts with `just check ..` and compare files around a command with `--watch`. The Docker daemon manages its own storage (#136).
- `just run claude`, `just run codex` and `just run agy` start a CLI, and `just run shell` a shell (#102). Each starts the container if needed. `just setup slug` gives a checkout its own image and container names (#82).
- `just setup workspace DIR` chooses the directory to mount (#87). The workspace keeps its host path in the container, so the agents find the same memory and history (#72).
- `just setup memory separate` keeps the logins, settings and memory of a checkout apart from the host, in `data/memory/`; `shared` is the default (#92).
- `just setup memory login` keeps only the logins apart, for another account with the host's memory, settings and history (#120).
- `just setup mount DIR` mounts another directory of the host, and `just setup home` the whole home directory (#115). The container does not start if a mount would create a directory on the host; the message gives the command that helps.
- `gh` and `just` in the image, and the host's GitHub login for `gh` and for Git over HTTPS, so the agents can push and open pull requests (#105). `just run` tells when the host keeps that login in its keyring, which the container cannot read (#118).
- The host's ssh-agent (#125) and ccstatusline settings (#117), if they exist, and `ssh` and `rsync` in the image (#114).
- `just setup herdr on` lets the agents in the container use the host's herdr, and herdr lists them as agents (#122). Off by default: it gives the container control of the host's panes.
- `just setup sessions on` lets Claude Code sessions in the containers and on the host list and message each other (#124). Off by default.
- `just setup mode host` uses the container only for its separate logins: the network, Docker, home directory, herdr and sessions are the host's, and the container is not privileged (#123). `no-network` and `no-docker` keep those out, and `just setup mode container` restores the previous settings. Access to a rootful socket gives host administrator privileges. Single-directory checks reject the external socket and `/tmp` mounts. Host mode leaves inner Docker data unused.
- Rootless Docker support. The agents run as the host user, without root, and the inner Docker can run containers (#69, #70).
- Rewritten READMEs, from a clean host to a running agent, and to login, separate memory and cleanup. CI runs their commands and checks that the four languages match (#83).
- `LICENSE` (Apache 2.0) (#41).

### Changed

- The CLIs are pinned to exact versions and do not update themselves.
- The image no longer keeps npm's download cache, so it is about 0.7 GB smaller. The Dockerfile also has a `runtime` stage without build tools; the commands still use `devel` (#114).

### Fixed

- Empty `DOCKER_HOST` values keep the inner Docker data mount. A nonempty value in the container reports the skipped mount on stderr (#137).
- With separate memory, the pre-run hook leaves the host home untouched unless it needs mount points for the whole home. Explicitly shared Claude sessions still use the host session directory (#135).
- Concurrent starts copy initial settings atomically and serialize rootless ownership changes. Containers started by `just run` and `just in` now respond to the stop signal. See the [three-worktree tests and authentication limits](../test/TEST.md#concurrent-clis) (#138).
- Error messages from commands in the container were lost without a terminal (#96). `just` no longer keeps logs of `build` and `stop` in `log/` until base fixes this.
- Codex in the container replaced the state of the host's Codex daemon. It no longer starts the daemon by itself, and no longer offers an update that the next container would lose (#99).
- Claude Code sessions in two containers could overwrite each other in the shared session list, because their pids were the same (#124).
- The container uses the host's terminal type and colours (#116).
- The Codex sandbox could not start on hosts whose AppArmor limits user namespaces (#119).
- `just run` stops when the chosen workspace does not exist, instead of creating an empty directory (#117).
- The inner `dockerd` could not start, because the unprivileged user cannot write its log to `/var/log`.
- The inner Docker did not come back after the container restarted, because of stale pid files (#80).
- The release archives hold everything needed to build. CI unpacks and builds both before a release (#81).

## [v2.0.0] - 2026-03-28

### Added
- migrate from docker_setup_helper to template

### Changed
- remove docker_setup_helper subtree and local CI workflows

### Fixed
- use custom .hadolint.yaml for agent repos
- copy only non-GUI smoke tests from template

## [v1.5.0] - 2026-03-25

### Added
- add subtree docs, i18n, and version check (#1)
- add config symlink to docker_setup_helper/src/config

### Changed
- move smoke/ to test/smoke/
- move READMEs to doc/, entrypoint.sh to script/

## [v1.4.0] - 2026-03-20

### Changed
- test: add script_help.bats for shell script -h/--help tests

## [v1.3.1] - 2026-03-19

### Added
- add stop.sh for stopping background containers

## [v1.3.0] - 2026-03-19

### Added
- auto down before up -d, remove stop.sh
- add stop.sh to clean up background containers

### Changed
- exec.sh use -t flag for target, args as command

## [v1.2.1] - 2026-03-19

### Changed
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from 3c969ca..e29f35a
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from 3bafb77..3c969ca
- remove lint-worker.yaml, lint runs in Dockerfile test stage

## [v1.2.0] - 2026-03-19

### Added
- add ShellCheck + Hadolint to Dockerfile test stage

## [v1.1.1] - 2026-03-18

- Maintenance release

## [v1.1.0] - 2026-03-18

### Added
- always regenerate .env on build/run, add --no-env flag

### Changed
- add agent-specific hadolint ignores (DL3015/DL3016/DL3059)
- add .hadolint.yaml to ignore inapplicable rules
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from ad9e7f8..3bafb77
- add ShellCheck and Hadolint static analysis

### Fixed
- suppress shellcheck warnings in entrypoint.sh

## [v1.0.0] - 2026-03-18

### Added
- add -h/--help support to all interactive scripts

### Changed
- unify help text to usage() function, add smoke test tables
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from f80a781..ad9e7f8
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from 2c15ade..f80a781
- Squashed 'docker_setup_helper/' changes from 6924234..2c15ade
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from 05c341f..6924234
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from f08786a..05c341f
- update docker_setup_helper subtree
- Squashed 'docker_setup_helper/' changes from 6f75fb6..f08786a
- update docker_setup_helper subtree
- Update CUDA to 13.1.1 + cuDNN on Ubuntu 24.04
- Remove incorrectly named README_zh-TW.md (replaced by README.zh-TW.md)
- Add Traditional Chinese README
- Add detach mode to run.sh and rewrite exec.sh

### Fixed
- release-worker.yaml archive list and exec.sh bugs
- update CUDA version in .env.example comment

