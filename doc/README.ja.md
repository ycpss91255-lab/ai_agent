**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **[简体中文](README.zh-CN.md)** | **日本語**

# AI Agent 開発環境

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml) [![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

**Claude Code**、**OpenAI Codex**、**Antigravity（agy）** を 1 つにまとめた開発コンテナです。3 つの CLI はホストの memory、設定、skills、hooks、ログインを共有し、コンテナ内には独立した Docker daemon があります。

## クイックスタート

Docker（Compose v2 を含む）、[`just`](https://github.com/casey/just)、x86_64 のホストが必要です。先にホストで各 CLI にログインしてください。

```bash
just docker build
just docker run            # コンテナのシェルに入る
just docker run claude     # または codex、agy
just docker exec           # 実行中のコンテナで別のシェルを開く
just docker stop
```

## ホストと共有する内容

| ホスト | コンテナ | モード |
|---|---|---|
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents` | ホームの同じパス | 読み書き可 |
| workspace | 同じ絶対パスと `~/work` | 読み書き可 |
| `~/.claude.json` | `~/.claude.json` | コンテナ作成時にコピー |

- 各 CLI は memory、信頼設定、履歴を絶対パスで管理するため、workspace はホストと同じパスにもマウントします。`~/work` で起動した CLI は自動でそのパスに移動し、rootless Docker ではシェルも移動します。
- ログインは共有なので、コンテナ内で更新された token はホストにも反映されます。
- コンテナ内の Claude が `~/.claude.json` に加えた変更は、ホストに反映されません。
- **これはサンドボックスではありません。** コンテナ内の agent はホストの agent 設定と hooks を変更でき、ホストはそれを実行します。内側の Docker のため、コンテナは privileged で動作します。

## Rootless Docker

Rootless Docker ではホストのユーザーがコンテナの uid 0 に対応するため、イメージの uid 1000 はホストのファイルを使えません。`as-host-user` は user namespace の中でコマンドを実行し、uid 1000 をホストのユーザーに対応させます。非 root のままで、capability も持ちません。シェルと 3 つの CLI は自動で使用します。その他の単発コマンドには明示的に付けてください。

```bash
just docker run as-host-user python3 script.py
```

この中では `sudo` は使えません。root が必要な場合は `docker exec -u root <container> bash` を使ってください。

## CLI の更新

バージョンは `Dockerfile` で固定し、自動更新は無効にしています。npm のバージョンを変更するか、[manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) に従って `AGY_URL` と `AGY_SHA512` を更新し、再ビルドしてください。

## 設定

`setup.toml` でマウント、ネットワーク、権限を管理し、`setup.local.toml` でマシンごとに上書きします。詳細は [`.base/README.md`](../.base/README.md)、テスト一覧は [TEST.md](test/TEST.md) を参照してください。

## 既知の制限

- GPU 版は現在の base にまだ移植していません。
- `.env.gpg`（暗号化した API key）は `just docker run` では未検証です。このコマンドは entrypoint を通りません。
