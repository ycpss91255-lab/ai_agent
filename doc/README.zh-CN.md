**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **简体中文** | **[日本語](README.ja.md)**

# AI Agent 开发环境

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml) [![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

一个同时装有 **Claude Code**、**OpenAI Codex**、**Antigravity（agy）** 的开发容器。三者共用主机的 memory、设置、skills、hooks 与登录，容器内另有独立的 Docker daemon。

## 快速开始

需要 Docker（含 Compose v2）、[`just`](https://github.com/casey/just) 与 x86_64 主机。请先在主机登录各家 CLI。

```bash
just docker build
just docker run            # 进入容器的 shell
just docker run claude     # 或 codex、agy
just docker exec           # 在运行中的容器再开一个 shell
just docker stop
```

## 与主机共用的内容

| 主机 | 容器 | 模式 |
|---|---|---|
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents` | 主目录下相同路径 | 可读写 |
| workspace | 相同的绝对路径，以及 `~/work` | 可读写 |
| `~/.claude.json` | `~/.claude.json` | 创建容器时复制 |

- 三家都以绝对路径对应 memory、信任与历史，所以 workspace 保留主机的路径。在 `~/work` 启动的 CLI 会自动切换过去；rootless Docker 下，shell 也会。
- 登录是共用的，容器内刷新的 token，主机也同步更新。
- 容器内的 Claude 对 `~/.claude.json` 的修改不会写回主机。
- **这不是沙箱。** 容器内的 agent 能修改主机的 agent 设置与 hooks，而主机会执行它们。因为有内层 Docker，容器以 privileged 运行。

## Rootless Docker

Rootless Docker 下，主机用户对应到容器的 uid 0，所以镜像的 uid 1000 不能使用主机的文件。`as-host-user` 会在一层 user namespace 内执行命令，把 uid 1000 对应到主机用户：仍是非 root，也没有任何 capability。shell 与三家 CLI 会自动使用；其他单次命令要自己加上：

```bash
just docker run as-host-user python3 script.py
```

其中不能使用 `sudo`。需要 root 时用 `docker exec -u root <container> bash`。

## 更新 CLI

版本固定在 `Dockerfile`，并已关闭自动更新。修改 npm 版本，或依 [manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) 更新 `AGY_URL` 与 `AGY_SHA512`，再重新构建。

## 设置

`setup.toml` 管理挂载、网络与权限；`setup.local.toml` 是各机器的覆盖设置。详见 [`.base/README.md`](../.base/README.md)。测试清单见 [TEST.md](test/TEST.md)。

## 已知缺口

- GPU 版尚未移植到目前的 base。
- `.env.gpg`（加密 API key）搭配 `just docker run` 尚未测试，因为该命令不经过 entrypoint。
