# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **[简体中文](README.zh-CN.md)** | **[日本語](README.ja.md)**

Claude Code、OpenAI Codex、Antigravity CLI（`agy`）を 1 つのコンテナで使います。ホストのメモリ、設定、ログインを共有します。

> [!WARNING]
> サンドボックスではありません。コンテナ内の agent は、ワークスペースと、ホストの agent 設定および hooks を読み書きできます。その hooks はホストで実行されます。コンテナ内で独自の Docker daemon が動くため、privileged で実行します。

## 目次

- [クイックスタート](#クイックスタート)
- [日常の使い方](#日常の使い方)
- [ホストと共有する内容](#ホストと共有する内容)
- [設定](#設定)
- [Rootless Docker](#rootless-docker)
- [CLI の更新](#cli-の更新)
- [開発とテスト](#開発とテスト)
- [制限](#制限)
- [関連リポジトリ](#関連リポジトリ)

## クイックスタート

**前提条件**

- Linux x86_64 ホスト、または WSL 2。
- Docker Engine と Compose v2。rootful でも rootless でも使えます。Docker を使う権限が必要です。
- `git`、`curl`、`bash`。
- 使う CLI にホストでログインしておきます。コンテナは同じログインを使います。

リポジトリを clone します。以降のコマンドはすべて checkout のルートで実行します。

```bash
git clone https://github.com/ycpss91255-lab/ai_agent.git
cd ai_agent
```

このプロジェクトが固定しているバージョンの [`just`](https://just.systems) をインストールし、`export` の行をシェルの起動ファイルに追加します。`~/.local/bin/just` がすでにある場合、インストーラーは `already exists` と表示して停止します。置き換えるには `bash -s --` の後に `--force` を付けます。

```bash
curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"
export PATH="$HOME/.local/bin:$PATH"
```

この checkout を一度だけ設定し、image をビルドします。`just setup slug` は、この checkout 専用の image 名とコンテナ名を設定します。`just setup workspace` は、プロジェクトを置くディレクトリを指定します。ディレクトリは存在している必要があり、パスに空白とコロンは使えません。

```bash
just setup slug
just setup workspace ~/projects
just docker build
```

agent を起動します。最初のコマンドはコンテナも起動します。

```bash
just run claude
just run codex
just run agy
```

## 日常の使い方

引数は CLI に渡され、CLI の終了コードが返ります。agent はワークスペースのディレクトリで起動します。複数のターミナルを同時に開けます。すべて同じコンテナを共有し、停止するまで動き続けます。ホストまたは Docker の再起動後は、`just run` を実行するとコンテナを作り直します。

```bash
just run claude --version
just docker exec bash
just docker stop
```

| コマンド | 結果 |
| --- | --- |
| `just run claude`、`just run codex`、`just run agy` | CLI を起動。コンテナが動いていなければ一緒に起動 |
| `just docker exec bash` | 実行中のコンテナでシェルを開く |
| `just docker stop` | コンテナを停止して削除。共有ディレクトリ以外のファイルは失われる |
| `just docker build` | 更新後に image を再ビルド。実行中のコンテナは `just docker stop` まで古いまま |
| `just docker setup apply` | 設定ファイルの変更を適用。実行中のコンテナは `just docker stop` まで古いまま |

## ホストと共有する内容

| ホスト | コンテナ | モード |
| --- | --- | --- |
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents` | ホームディレクトリ下の同じパス | 読み書き可。なければ作成 |
| ワークスペース | 同じ絶対パスと `~/work` | 読み書き可 |
| `~/.claude.json` | `~/.claude.json` | コンテナ作成時にコピー |

- agent はメモリ、信頼設定、履歴を絶対パスで探すため、ワークスペースはホストのパスのままです。`~/work` で起動した CLI はそのパスに移動します。rootless Docker ではシェルも移動します。
- コンテナ内で更新された token は、ホストにも反映されます。
- コンテナ内の Claude が `~/.claude.json` に加えた変更は、ホストに反映されません。

## 設定

`setup.toml` は既定値です。変更は Git が無視する `setup.local.toml` に書き、`just docker setup apply` と `just docker stop` を実行します。次の `just run` から新しい設定が使われます。`setup.local.toml` のリストは、`setup.toml` のリスト全体を置き換えます。

| 設定 | 既定値 | 説明 |
| --- | --- | --- |
| `[[image.rules]]`、`[project] name` | `ai_agent` | image と Compose project の名前。`just setup slug` が書き込む |
| `[[volumes]]` | ワークスペースと agent のディレクトリ | マウント。先頭がワークスペースで、`just setup workspace` が書き込む |
| `[[build.args]]` | 台湾のミラー、`Asia/Taipei` | APT ミラーとタイムゾーン |
| `[network] mode` | `bridge` | rootless Docker で内側の Docker に必要 |
| `[security] privileged` | `true` | 内側の Docker に必要 |

`just setup workspace` を実行しない場合、ワークスペースは名前が `_ws` で終わる最も近い親ディレクトリです。なければ checkout 自体になります。すべての設定は [`.base/README.md`](../.base/README.md) を参照してください。

## Rootless Docker

rootless Docker では、ホストのユーザーがコンテナ内で uid 0 になるため、image の uid 1000 はホストのファイルを使えません。`as-host-user` は user namespace でコマンドを実行し、uid 1000 をホストのユーザーに対応させます。root ではなく、capability もありません。CLI と対話シェルは自動で使います。ほかのコマンドには自分で付けます。

```bash
just docker exec as-host-user python3 script.py
```

この中では `sudo` を使えません。root が必要な場合は `docker exec -it -u root <container> bash` を使います。

## CLI の更新

バージョンは [`Dockerfile`](../Dockerfile) で固定され、CLI は自動更新しません。npm のバージョン、または [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) に従って `AGY_URL` と `AGY_SHA512` を変更し、`just docker build` と `just docker stop` を実行します。次の `just run` から新しいバージョンが起動します。

## 開発とテスト

テストは `test` image のビルド中に実行されます。

```bash
just docker build test
```

[テスト一覧](test/TEST.md) · [ユーザーコマンドと CI カバレッジ](test/COMMANDS.md) · [Changelog](changelog/CHANGELOG.md)

## 制限

- GPU には対応していません。GPU 版は移植していません（[#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)）。
- `agy` を x86_64 版に固定しているため、x86_64 のみ対応します。
- `encrypt_env.sh` で暗号化した API key は、CLI に渡りません。代わりにホストでログインしてください。

## 関連リポジトリ

| リポジトリ | 役割 |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | 組織のコンテナで共有するスクリプト、テスト、CI |
