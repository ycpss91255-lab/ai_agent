**[English](../README.md)** | **繁體中文** | **[简体中文](README.zh-CN.md)** | **[日本語](README.ja.md)**

# AI Agent 開發環境

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml) [![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

一個同時裝有 **Claude Code**、**OpenAI Codex**、**Antigravity（agy）** 的開發容器。三者共用 host 的 memory、設定、skills、hooks 與登入，容器內另有獨立的 Docker daemon。

## 快速開始

需要 Docker（含 Compose v2）、[`just`](https://github.com/casey/just) 與 x86_64 主機。請先在 host 登入各家 CLI。

```bash
just docker build
just docker run            # 進入容器的 shell
just docker run claude     # 或 codex、agy
just docker exec           # 在執行中的容器再開一個 shell
just docker stop
```

## 與 host 共用的內容

| Host | 容器 | 模式 |
|---|---|---|
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents` | 家目錄下相同路徑 | 可讀寫 |
| workspace | 相同的絕對路徑，以及 `~/work` | 可讀寫 |
| `~/.claude.json` | `~/.claude.json` | 建立容器時複製 |

- 三家都以絕對路徑對應 memory、信任與歷史，所以 workspace 保留 host 的路徑。在 `~/work` 啟動的 CLI 會自動切過去；rootless Docker 下，shell 也會。
- 登入是共用的，容器內刷新的 token，host 也同步更新。
- 容器內的 Claude 對 `~/.claude.json` 的修改不會寫回 host。
- **這不是沙箱。** 容器內的 agent 能修改 host 的 agent 設定與 hooks，而 host 會執行它們。因為有內層 Docker，容器以 privileged 執行。

## Rootless Docker

Rootless Docker 下，host 使用者對應到容器的 uid 0，所以 image 的 uid 1000 不能使用 host 的檔案。`as-host-user` 會在一層 user namespace 內執行指令，把 uid 1000 對應到 host 使用者：仍是非 root，也沒有任何 capability。shell 與三家 CLI 會自動使用；其他單次指令要自己加上：

```bash
just docker run as-host-user python3 script.py
```

其中不能使用 `sudo`。需要 root 時用 `docker exec -u root <container> bash`。

## 更新 CLI

版本鎖定在 `Dockerfile`，並已關閉自動更新。修改 npm 版本，或依 [manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) 更新 `AGY_URL` 與 `AGY_SHA512`，再重新 build。

## 設定

`setup.toml` 管理掛載、網路與權限；`setup.local.toml` 是各機器的覆寫。詳見 [`.base/README.md`](../.base/README.md)。測試清單見 [TEST.md](test/TEST.md)。

## 已知缺口

- GPU 版尚未移植到目前的 base。
- `.env.gpg`（加密 API key）搭配 `just docker run` 尚未測試，因為該指令不經過 entrypoint。
