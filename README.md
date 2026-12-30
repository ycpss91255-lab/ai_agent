# AI Agent Dev Environment

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml) [![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](./LICENSE)

**[English](README.md)** | **[繁體中文](doc/README.zh-TW.md)** | **[简体中文](doc/README.zh-CN.md)** | **[日本語](doc/README.ja.md)**

One development container with **Claude Code**, **OpenAI Codex** and **Antigravity (agy)**. The three share the host's memory, settings, skills, hooks and logins, and can use an isolated Docker daemon inside the container.

## Quick start

Needs Docker with Compose v2, [`just`](https://github.com/casey/just), and an x86_64 host. Log in to each CLI on the host first.

```bash
just docker build
just docker run            # shell in the container
just docker run claude     # or codex, agy
just docker exec           # another shell in the running container
just docker stop
```

## What is shared with the host

| Host | Container | Mode |
|---|---|---|
| `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents` | same path under the home | read-write |
| the workspace | the same absolute path, and `~/work` | read-write |
| `~/.claude.json` | `~/.claude.json` | copied when the container is created |

- The agents key memory, trust and history on the absolute path, so the workspace keeps its host path. CLIs started in `~/work` move there; under rootless Docker, shells do too.
- Logins are shared, so a token refreshed in the container is refreshed for the host.
- Changes Claude makes to `~/.claude.json` in the container do not reach the host.
- **This is not a sandbox.** An agent in the container can change the host's agent settings and hooks, which the host then runs. The container is privileged because of the inner Docker.

## Rootless Docker

Under rootless Docker the host user is container uid 0, so the image's uid 1000 cannot use the host's files. `as-host-user` runs a command in a user namespace that maps uid 1000 onto the host user: it stays non-root and has no capabilities. Shells and the three CLIs use it automatically; for any other one-shot command write it out:

```bash
just docker run as-host-user python3 script.py
```

`sudo` does not work inside it. For root, use `docker exec -u root <container> bash`.

## Updating the CLIs

Versions are pinned in the `Dockerfile` and self-update is off. Edit the npm versions, or `AGY_URL` and `AGY_SHA512` from the [manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json), then rebuild.

## Configuration

`setup.toml` holds mounts, network and privileges; `setup.local.toml` overrides it per machine. See [`.base/README.md`](.base/README.md). Tests are listed in [TEST.md](doc/test/TEST.md).

## Known gaps

- The GPU variant has not been ported to the current base.
- `.env.gpg` (encrypted API keys) is untested with `just docker run`, which does not pass through the entrypoint.
