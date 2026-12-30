# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](LICENSE)

**[English](README.md)** | **[繁體中文](doc/README.zh-TW.md)** | **[简体中文](doc/README.zh-CN.md)** | **[日本語](doc/README.ja.md)**

Run Claude Code, OpenAI Codex and Antigravity CLI (`agy`) in one container that shares the host's memory, settings and logins.

> [!WARNING]
> This is not a sandbox. An agent in the container can read and write your workspace and the host's agent settings and hooks, which the host then runs. The container is privileged because it runs its own Docker daemon.

## Table of contents

- [Quick start](#quick-start)
- [Daily use](#daily-use)
- [What is shared with the host](#what-is-shared-with-the-host)
- [Configuration](#configuration)
- [Rootless Docker](#rootless-docker)
- [Update the CLIs](#update-the-clis)
- [Development and tests](#development-and-tests)
- [Limitations](#limitations)
- [Related repositories](#related-repositories)

## Quick start

**Prerequisites**

- A Linux x86_64 host, or WSL 2.
- Docker Engine with Compose v2, rootful or rootless. Your account needs access to it.
- `git`, `curl` and `bash`.
- A login for each CLI you want to use, made on the host. The container uses the same login.

Clone the repository. Run all remaining commands from the checkout root.

```bash
git clone https://github.com/ycpss91255-lab/ai_agent.git
cd ai_agent
```

Install the project's pinned version of [`just`](https://just.systems). Add the `export` line to your shell startup file. If `~/.local/bin/just` exists, the installer stops with `already exists`; add `--force` after `bash -s --` to replace it.

```bash
curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"
export PATH="$HOME/.local/bin:$PATH"
```

Set up this checkout once, then build the image. `just setup slug` gives the checkout its own image and container names. `just setup workspace` chooses the directory that holds your projects; the path must exist and contain no spaces or colons.

```bash
just setup slug
just setup workspace ~/projects
just docker build
```

Start an agent. The first command also starts the container.

```bash
just run claude
just run codex
just run agy
```

## Daily use

Arguments go to the CLI, and its exit code comes back. The agents start in the workspace directory. Open as many terminals as you like; they share one container, which keeps running until you stop it. After the host or Docker restarts, `just run` creates the container again.

```bash
just run claude --version
just docker exec bash
just docker stop
```

| Command | Result |
| --- | --- |
| `just run claude`, `just run codex`, `just run agy` | Start a CLI, and the container if it is not running |
| `just docker exec bash` | Open a shell in the running container |
| `just docker stop` | Stop and remove the container; files outside the shared directories are lost |
| `just docker build` | Build the image again after an update; a running container keeps the old one until `just docker stop` |
| `just docker setup apply` | Apply changes to the setup files; a running container keeps the old ones until `just docker stop` |

## What is shared with the host

| Host | Container | Mode |
| --- | --- | --- |
| `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents` | Same path under the home directory | Read-write; created if missing |
| The workspace | The same absolute path, and `~/work` | Read-write |
| `~/.claude.json` | `~/.claude.json` | Copied when the container is created |

- The agents look up memory, trust and history by absolute path, so the workspace keeps its host path. A CLI started in `~/work` moves there; under rootless Docker, shells do too.
- A token refreshed in the container is refreshed for the host.
- Changes Claude makes to `~/.claude.json` in the container do not reach the host.

## Configuration

`setup.toml` holds the defaults. Put your changes in `setup.local.toml`, which Git ignores, then run `just docker setup apply` and `just docker stop`. The next `just run` uses them. A list in `setup.local.toml` replaces the whole list in `setup.toml`.

| Setting | Default | Description |
| --- | --- | --- |
| `[[image.rules]]`, `[project] name` | `ai_agent` | Image and Compose project names; written by `just setup slug` |
| `[[volumes]]` | Workspace and agent directories | Mounts; the first is the workspace, written by `just setup workspace` |
| `[[build.args]]` | Taiwan mirrors, `Asia/Taipei` | APT mirrors and time zone |
| `[network] mode` | `bridge` | The inner Docker needs it under rootless Docker |
| `[security] privileged` | `true` | The inner Docker needs it |

Without `just setup workspace`, the workspace is the nearest parent directory whose name ends in `_ws`, or the checkout itself. All settings are described in [`.base/README.md`](.base/README.md).

## Rootless Docker

Under rootless Docker the host user is uid 0 in the container, so the image's uid 1000 cannot use the host's files. `as-host-user` runs a command in a user namespace that maps uid 1000 onto the host user, without root or capabilities. The CLIs and interactive shells use it automatically. Add it to any other command:

```bash
just docker exec as-host-user python3 script.py
```

`sudo` does not work inside it. For root, use `docker exec -it -u root <container> bash`.

## Update the CLIs

The versions are pinned in the [`Dockerfile`](Dockerfile) and the CLIs do not update themselves. Edit the npm versions, or `AGY_URL` and `AGY_SHA512` from the [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json), then run `just docker build` and `just docker stop`. The next `just run` starts the new versions.

## Development and tests

The tests run while the `test` image is built.

```bash
just docker build test
```

[Test list](doc/test/TEST.md) · [User commands and CI coverage](doc/test/COMMANDS.md) · [Changelog](doc/changelog/CHANGELOG.md)

## Limitations

- No GPU support: the GPU variant was not ported ([#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)).
- x86_64 only, because `agy` is pinned to that build.
- API keys encrypted with `encrypt_env.sh` do not reach the CLIs. Log in on the host instead.

## Related repositories

| Repository | Role |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | Shared scripts, tests and CI for the organization's containers |
