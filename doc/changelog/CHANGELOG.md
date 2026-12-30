**[English](CHANGELOG.md)** | **[繁體中文](CHANGELOG.zh-TW.md)** | **[简体中文](CHANGELOG.zh-CN.md)** | **[日本語](CHANGELOG.ja.md)**

# Changelog

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `LICENSE` (Apache 2.0) and CI / License badges in
  `README.md` + 3 translated READMEs (#41). Fresh add
  -- repo previously had no LICENSE and no badges. Aligns with
  the org-wide Apache 2.0 migration tracked across 17 sister
  repos.
- `just run claude`, `just run codex` and `just run agy` start a CLI, and the container if needed. `just setup slug` gives a checkout its own image and Compose project names (#82). `just setup workspace DIR` chooses the directory to mount (#87).
- Rewritten READMEs, from a clean host to a running agent. CI runs their commands and checks that the four languages match (#83).
- `merge_group` trigger and a `ci-rollup` check in the main workflow, so the merge queue can be enabled (#66).

### Changed
- Share the host's `~/.claude`, `~/.codex`, `~/.gemini` and `~/.agents` read-write, and mount the workspace at its host path so the agents find the same memory and history. The container is not a sandbox. Replaces the credential copy at startup (#72).
- Replace Gemini CLI with Antigravity CLI (`agy`), pinned and verified by sha512, linux/amd64 only (#71).
- Re-establish `.base/` at base v0.43.0-rc9 (was v0.41.0) instead of upgrading (#63): `setup.toml` replaces `setup.conf`, commands run through `just docker <verb>`, `script/entrypoint.sh` is now a bringup sourced by base's orchestrator (#62), and smoke tests live under `test/bats/smoke/`.
- Pin the npm agent CLIs to exact versions. Turn GUI forwarding off: it mounted the host's `XDG_RUNTIME_DIR`, which holds the rootless Docker socket.
- Remove `post_setup.sh`, which no wrapper called, and the `config/` snapshots that shadowed base's defaults.
- Rename `ycpss91255-docker` to `ycpss91255-lab` in the READMEs and workflows (#67).
- Align English `README.md` with the template framework reference applied in `ycpss91255-docker/ros1_bridge#63` (merge `148c411`): add CI status badge under the H1 title, move the 4-language switch link below the title, and refresh the Directory Structure block so wrapper-symlink targets point at `template/script/docker/<name>` and the obsolete `.template_version` row is dropped (the version pin moved to `template/.version` in template v0.16.0). Translations under `doc/` are intentionally untouched and will be fanned out in a follow-up PR.

### Fixed
- The inner Docker did not come back after the container restarted, because of a stale pid file (#80).
- The release archives could not be used: `justfile`, `setup.toml`, `config/`, `encrypt_env.sh` and `LICENSE` were missing. CI now unpacks and builds both archives before a release (#81).
- The inner Docker could not run containers on a rootless host. runc now keeps a permitted `oom_score_adj`, and the container uses the bridge network (#70).
- Under rootless Docker the agents could not read the host user's 0600 files or write bind mounts. They now run in a user namespace mapped to the host user, still non-root (#69).
- The inner `dockerd` never started: its log redirect ran as the unprivileged user, who cannot write `/var/log`.
- Restore `.env.example` (removed during APT-mirror refactor) so `setup.sh`'s IMAGE_NAME detection has its documented fallback. Without this, any checkout under a non-`docker_*` / non-`*_ws` directory name falls through to `IMAGE_NAME=unknown`.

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

