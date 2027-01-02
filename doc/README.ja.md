# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **[简体中文](README.zh-CN.md)** | **[日本語](README.ja.md)**

Claude Code、OpenAI Codex、Antigravity CLI（`agy`）を 1 つのコンテナで使います。ホストのメモリ、設定、ログインを共有します。

> [!WARNING]
> サンドボックスではありません。コンテナ内の agent は、ワークスペースと、ホストの agent 設定および hooks を読み書きできます。その hooks はホストで実行されます。あなたの GitHub ログインも使えます。コンテナ内で独自の Docker daemon が動くため、privileged で実行します。[ホストモード](#ホストモード)ではどちらも使いませんが、ホストの Docker を使えます。

## 目次

- [クイックスタート](#クイックスタート)
- [専用ディレクトリにまとめる](#専用ディレクトリにまとめる)
- [ログイン](#ログイン)
- [日常の使い方](#日常の使い方)
- [ホストの会話をコンテナで再開する](#ホストの会話をコンテナで再開する)
- [ホストと共有する内容](#ホストと共有する内容)
- [ほかのディレクトリをマウントする](#ほかのディレクトリをマウントする)
- [メモリとログインを分ける](#メモリとログインを分ける)
- [複数のワークスペース](#複数のワークスペース)
- [herdr](#herdr)
- [セッション間のメッセージ](#セッション間のメッセージ)
- [ホストモード](#ホストモード)
- [設定](#設定)
- [Rootless Docker](#rootless-docker)
- [更新](#更新)
- [削除](#削除)
- [開発とテスト](#開発とテスト)
- [制限](#制限)
- [関連リポジトリ](#関連リポジトリ)

## クイックスタート

**前提条件**

- Linux x86_64 ホスト、または WSL 2。
- Docker Engine と Compose v2。rootful でも rootless でも使えます。Docker を使う権限が必要です。
- `git`、`curl`、`bash`、GNU coreutils、`flock`（util-linux）。
- 使う CLI のアカウント。[ログイン](#ログイン)を参照してください。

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

agent を起動するか、コンテナ内でシェルを開きます。最初のコマンドはコンテナも起動します。

```bash
just run claude
just run codex
just run agy
just run shell
```

## 専用ディレクトリにまとめる

ローカルの rootful Docker を使う共有ホストでは、新しい非公開ディレクトリと Bash、`python3` を用意し、その直下にクローンします。リポジトリに移動し、`just` の**インストール前**に専用シェルで `source script/local/one-directory.sh ..` を実行します。新しいシェルごとに実行し、起動ファイルの編集は省きます。`HOME` が変わり、履歴の保存とこのシェルからの ssh-agent、herdr への接続が無効になります。シェルを終了すると元に戻ります。

上記の手順でインストールと設定を行います。先に `~/projects` を作成し、ワークスペースを選んだらビルド前に `just setup memory separate` と `just check ..` を実行します。失敗したら中止してください。すべてのワークスペースと追加マウントを専用ディレクトリ内に置きます。

ホストへの書き込み先（専用ディレクトリからの相対パス）

- インストーラー — `home/.local/bin/just`
- Docker CLI と buildx — `home/.docker/`, `home/.docker/buildx/`
- 一時ファイルと実行時ソケット — `tmp/`, `run/`
- ホーム、XDG 設定、キャッシュと状態 — `home/`
- リポジトリ、生成した設定、ログと独立したメモリ — `ai_agent/`, `ai_agent/data/memory/`
- プロジェクト — `home/projects/`

**例外**は Docker daemon が管理するイメージ、コンテナ層、ボリューム、ビルドキャッシュとコンテナログです。daemon が返すデータディレクトリは表示のみで、失敗には含めません。本プロジェクトから移動できません。規則の対象なら利用前に管理者に設定を確認してください。

`just check ..` は設定と各プロファイルを含む予定および実行中の bind マウント元を読み取り専用も含めて表示します。シンボリックリンクを解決し、範囲外のパスや検査の失敗があれば非ゼロで終了します。このモードでは `just run` も入る前に検査します。特権コンテナに安全な隔離はありません。信頼できるファイルだけを使い、同時変更を避けてください。 起動時は選択した設定だけを検査します。コンテナのホーム配下の作業場所は専用ホームのマウントで隠れるため、`just setup home off` を使ってください。

このシェルで `just setup mode host` を選ぶと、ホストの Docker ソケットと `/tmp` のマウントが必要になります。検査で範囲外のパスを表示し、起動を拒否します。`just setup mode container` で以前の設定に戻せます。ホストモードでは `no-docker` を指定した場合も `docker-data` を使いません。

`just check .. --watch DIR -- COMMAND` で監視ディレクトリとコマンドを指定し、実行前後を比較できます。許可範囲外の変更を表示して失敗します。CI ではインストールから削除まで一時ホームを監視します。途中で消えたファイルや監視範囲外の変更は検出できず、他のプロセスの変更も含まれます。ハードリンクと入れ子のファイルシステムは別途確認してください。 監視先は許可ディレクトリの外に置きます。この CI 検査では各 CLI に `--version` だけを実行します。

## ログイン

ホストで CLI にログイン済みなら、コンテナは同じログインを使います。まだの場合は、ホストまたはコンテナからログインします。各コマンドは URL を表示します。任意のブラウザで開き、指示に従ってください。

```bash
just run claude auth login
just run codex login --device-auth
just run agy login --no-browser
```

ログインはコンテナの外に保存されるため、`just docker stop` の後も残ります：

| CLI | 保存場所 |
| --- | --- |
| Claude Code | `~/.claude/.credentials.json` |
| Codex | `~/.codex/auth.json` |
| `agy` | `~/.gemini/antigravity-cli/` |

[分けたメモリ](#メモリとログインを分ける)を使う場合、同じファイルは checkout の `data/memory/` にあります。

## 日常の使い方

引数は CLI に渡され、CLI の終了コードが返ります。agent はワークスペースのディレクトリで起動します。複数のターミナルを同時に開けます。すべて同じコンテナを共有し、停止するまで動き続けます。ホストまたは Docker の再起動後は、`just run` を実行するとコンテナを作り直します。

```bash
just run claude --version
just run shell
just docker stop
```

必要なコマンドはこれだけです：

| コマンド | 結果 |
| --- | --- |
| `just run claude`、`just run codex`、`just run agy` | CLI を起動。コンテナが動いていなければ一緒に起動 |
| `just run shell` | コンテナ内でシェルを開く。コンテナが動いていなければ一緒に起動 |
| `just docker stop` | コンテナを停止して削除。共有ディレクトリ以外のファイルは失われる |
| `just docker build` | 更新後に image を再ビルド。実行中のコンテナは `just docker stop` まで古いまま |

- それ以外は任意です：[メモリの分離](#メモリとログインを分ける)、[複数のワークスペース](#複数のワークスペース)、[ホストモード](#ホストモード)、[設定](#設定)。
- `just run "cd ~/projects/my-project && claude -r"` でコマンド全体をコンテナ内の Bash で実行できます。変数やコマンド置換をホストのシェルが展開しないようにするには、全体を一重引用符で囲みます。ディレクトリが見つからない場合はパスを確認し、必要に応じて `just setup mount DIR` と `just docker stop` を実行します。
- herdr が有効な場合、ホストのプロセス名には `claude`、`codex`、`agy` のうちコマンドとして最初に認識できた名前を使います。Bash がそのコマンドをスキップしても名前は変わりません。どれも認識できない場合、herdr の動作は `just run shell` と同じです。
- エージェントごとに端末または SSH 接続を開きます。メインのリポジトリと 3 つの Git worktree をすべてワークスペース内に置き、各シェルで別のブランチの worktree に移動します。メモリを分けても 3 つのプロセスは設定とログインを共有します。[検証結果と制限](test/TEST.md#concurrent-clis)では Claude Code 3 つ、Codex 3 つの同時実行を扱います。`agy` はログイン前までの確認です。
- ターミナルを閉じる前に CLI またはシェルを終了してください。終了しないと、`just docker stop` までコンテナ内で動き続けます。
- [herdr](https://herdr.dev) の pane でも、同じ `just run` コマンドを使います。agent にも herdr を使わせるには、[herdr](#herdr) を参照してください。

## ホストの会話をコンテナで再開する

ホストで作業が終わったら CLI を終了します。`just run shell` を実行し、`cd my-project` で元のプロジェクトと同じ絶対パスに移動します。`claude --resume` または `codex resume` で会話を選びます。保存済みの履歴だけを引き継ぎます。実行中のツールや端末の状態はホストに残ります。

`shared` と `memory login` は履歴を共有し、`mode host` も既定で共有します。`memory separate` では通常ホストの履歴は見えません。herdr、`sessions on`、ホーム全体のマウントは不要です。

## ホストと共有する内容

| ホスト | コンテナ | モード |
| --- | --- | --- |
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh` | ホームディレクトリ下の同じパス | 読み書き可。なければ作成 |
| ワークスペース | 同じ絶対パスと `~/work` | 読み書き可 |
| `~/.config/ccstatusline` | ホームディレクトリ下の同じパス | 読み書き可。存在する場合のみ |
| `SSH_AUTH_SOCK` の ssh-agent | 同じパス | 実行中の場合のみ |
| Claude Code のセッション一覧とソケット | `~/.claude/sessions` と `$XDG_RUNTIME_DIR/cc-socks` | 読み書き可能。ソケットは `just setup sessions on` を実行した場合のみ |
| herdr とそのソケット | `/usr/local/bin/herdr`。ソケットは同じパス | 読み取り専用。`just setup herdr on` を実行した場合のみ |
| `~/.claude.json`、`~/.gitconfig` | 同じパス | コンテナ作成時にコピー |

- agent はメモリ、信頼設定、履歴を絶対パスで探すため、ワークスペースはホストのパスのままです。`~/work` で起動した CLI はそのパスに移動します。rootless Docker ではシェルも移動します。
- コンテナ内で更新された token は、ホストにも反映されます。
- コンテナ内で `~/.claude.json` と `~/.gitconfig` に加えた変更は、ホストに反映されません。
- `gh` と HTTPS を使う Git は、ホストの GitHub ログインを使います。そのため agent は、あなたの権限で push や PR の作成ができます。`gh` の token がシステムの keyring にある場合、コンテナからは読めず、`just run` がコンテナの起動時に知らせます。ログインを共有するには、ホストで `gh auth login --insecure-storage` を実行してください。その後、token は `~/.config/gh/hosts.yml` に平文で保存されます。
- SSH はホストの ssh-agent を使うため、agent はその中のすべての鍵を使えます。鍵ファイルは、[マウントする](#ほかのディレクトリをマウントする)場合を除いて共有しません。コンテナは独自の `~/.ssh/known_hosts` を持ちます。渡したくない場合は、`SSH_AUTH_SOCK= just run shell` でコンテナを起動します。ホストの ssh-agent を再起動した場合や、ホストに SSH でログインし直したなどで `SSH_AUTH_SOCK` が変わった場合は、先に `just docker stop` を実行してください。
- サーバーへの最初の SSH 接続では鍵の確認を求められるため、端末がないと失敗します。先に `just run shell` で一度接続してください。`user.signingkey` が鍵ファイルのパスの場合、Git は署名できません。代わりに `key::<public key>` を使ってください。
- コンテナ内の Codex は、バックグラウンドの daemon を自動では起動しません。コンテナ内で `codex agents`、`codex app-server daemon`、`codex remote-control` を実行しないでください。これらは daemon を起動し、その状態は `~/.codex` にあるため、ホストの daemon の状態を上書きします。代わりに `codex agents --no-daemon` を使うか、Codex で `←` を押してください。

## ほかのディレクトリをマウントする

agent にホストの別のディレクトリを使わせるには、それを指定します。例：`just setup mount ~/.ssh`。ホームディレクトリ全体をマウントするには、`just setup home` を実行します。その後、`just docker stop` を実行します。どちらも既定では無効です。

- **ホームディレクトリをマウントすると、agent はすべての鍵、パスワード、個人ファイルを読み取り、変更できます**。`~/.bashrc` など、ホストが実行するファイルも含みます。
- ディレクトリは同じ絶対パスのままで、読み書きできます。別のパスや読み取り専用にするには、`just setup mount DIR TARGET ro` を使います。`TARGET` は絶対パスです。読み取り専用は誤った書き込みを防ぎますが、セキュリティ境界ではありません。agent は privileged コンテナ内で `sudo` を使い、マウントを書き込み可能にできます。
- `just setup mount` は追加マウントと有効なホーム全体のマウントだけを表示します。`just setup mount DIR off` と `just setup home off` でファイルを残したまま解除できます。
- `DIR` は既存のディレクトリを指定します。同じマウント先は上書きされます。コンテナのホームとその親階層は指定できません。入れ子のマウント先がないと起動に失敗する場合があります。
- profile では `just in NAME mount` と `just in NAME home` を使います。新しい profile は、checkout で指定したディレクトリを引き継ぎますが、ホームディレクトリは引き継ぎません。

ホームディレクトリをマウントした場合：

- `~/.claude.json`、`~/.gitconfig`、`~/.ssh` はコピーではなくホストのファイルなので、変更はホストに反映されます。ワークスペースは絶対パスだけにあり、`~/work` にはありません。
- [メモリとログインの分離](#メモリとログインを分ける)も使えます。分けたディレクトリがホストのディレクトリを覆います。
- Bash は起動方法に応じてホストの `~/.bashrc` や `~/.profile` を読み込みます。そこで `~/.local/bin` が先頭に追加されても、直接起動した場合も、一連のコマンドやシェルで実行した場合も、`claude`、`codex`、`agy` は image で固定したバージョンを使います。ホストのほかのツールは検索パスに残ります。Bash は設定を読み込んだ後にコンテナの `DOCKER_HOST` を復元します。Docker は内側のデーモンに接続し、ホストモードでは選択したホストのソケットに接続します。
- 内側の Docker は `~/.docker` を使いません。その context と credential helper はホストのものなので、`DOCKER_CONFIG` は別の場所を指します。`~/.gitconfig` にある `gh` のパスがコンテナにない場合があるため、`GIT_CONFIG_*` 変数で image の `gh` を追加します。
- コンテナからは Wi-Fi 名や VPN が見えないため、それらを調べる `~/.ssh/config` の `Match exec` ルールは適用されません。その前に、`Match host NAME exec "test -e /.dockerenv"` で始まるコンテナ用の固定ルールを追加してください。
- Docker Compose 2.24.4 以降が必要です。

### 内側の Docker のイメージとビルドキャッシュを残す

初期設定ではコンテナを削除すると内側の Docker のデータも消えます。`just setup docker-data DIR` で既存のローカルディレクトリを選び、`just docker stop` を実行します。次の `just run shell` で `DIR/ai-agent-default` が `/var/lib/docker` にマウントされます。プロファイルでは `just in NAME docker-data DIR` と `just in NAME stop` を実行します。保存先は `DIR/ai-agent-profile-NAME` です。

- ext4 など `overlay2` に対応したファイルシステム上の自分専用のディレクトリを使い、ネットワークストレージは避けてください。overlay または BuildKit の読み取り専用マウントに失敗した場合や別のインスタンスがロックしている場合は起動しません。rootful と rootless の Docker では保存先を分けてください。コンテナに `DOCKER_HOST` が設定されている場合はマウントしません。
- **チェックアウトごとに異なる `DIR` を使ってください。2 つのチェックアウトで同じ `DIR` を指定すると Docker のデータを共有します。どちらで `clean` を実行しても両方のイメージとボリュームが削除されます。**
- `just setup docker-data` で保存先を確認できます。`just setup docker-data off` は次の停止後にマウントを無効にし、ファイルを残します。既存のイメージは移行しません。
- ボリュームや root、subuid が所有するファイルを含む**内側の Docker の全データを削除する**には、コンテナを停止し、設定を無効にしたりイメージを削除したりする前に `just setup docker-data clean DIR` または `just in NAME docker-data clean DIR` を実行します。選択したサブディレクトリだけを空にし、識別ファイルは残します。

## メモリとログインを分ける

既定では、コンテナはメモリ、設定、ログインをホストと共有します。この checkout だけホストと分けるには：

```bash
just setup memory separate
just docker stop
```

- 自動で切り替わるのは標準のマウント元だけです。警告に出たディレクトリは独自の `[[volumes]]` 設定や `just setup mount` の追加マウントを使い続けるため、ログインや履歴を共有している可能性があります。
- その後、agent は checkout 内の、Git が無視する `data/memory/` を使います。コンテナからログインし直してください。
- デフォルトでは、コンテナの起動時にホストのホームディレクトリに agent や GitHub CLI のディレクトリを作成しません。`just setup sessions on` を有効にすると、起動時に必要に応じて `~/.claude/sessions` を作成します。
- `just setup home` または `just in NAME home` でホームディレクトリ全体をマウントすると、起動時にホストにない agent と GitHub CLI のディレクトリをマウントポイントとして作成します。
- GitHub のログインを含め、ホストのメモリ、設定、ログインはコピーされません。agent に必要な場合は、`just run shell` で `gh auth login` を実行します。ステータスラインは既定の設定を使います。ssh-agent は引き続き渡されます。これはサンドボックスではありません。agent はワークスペースのすべてのファイルを使えます。
- `just setup memory shared` と `just docker stop` を実行すると、共有に戻ります。どちらのコマンドもファイルを削除しません。

ホストのメモリ、設定、履歴を使ったまま別のアカウントを使うには、`just setup memory login`、次に `just docker stop` を実行します。分かれるのはログインだけです。CLI を選ぶには、名前を付けます：`just setup memory login codex`。

- コンテナからログインし直してください。ログインは `data/login/` に保存され、コンテナでログインやログアウトをしても、ホストのログインは変わりません。別に保存するだけで、隠してはいません。agent はホストのログインを読み取れます。
- ホストにまだない設定、メモリ、履歴は、ホストに作成されます。それ以外の新しい最上位のファイルとディレクトリは、`data/login/` に残ります。ホストに後から追加されたものは、`just docker stop` の後に現れます。同名の場合、再起動後も `data/login/` のファイルや空でないディレクトリが優先されます。競合を解消する前に両方をバックアップしてください。
- その他のログインはホストのものを使います。`gh` と、共有する設定に含まれる token（`~/.claude/settings.json` の `apiKeyHelper` や `env` など）です。このような token がある場合、Claude Code がホストのアカウントを使うことがあります。
- `~/.claude.json` は、アカウントを除いて一度だけコピーされます。その後の変更（`claude mcp add --scope user` など）は、どちらの側で行っても、もう一方には反映されません。
- Codex の会話をアーカイブするには、`just run shell` で `codex archive` コマンドを使います。Codex の画面でのアーカイブは失敗するだけで、会話はそのまま残ります。
- ホストの `~/.codex/config.toml` に `cli_auth_credentials_store = "keyring"` がある場合、コンテナから Codex にログインできません。`"auto"` に変更すると、コンテナはファイルを、ホストは引き続き keyring を使います。
- 別のアカウントで `claude -r` を実行すると、確認のうえ、会話が新しい session にコピーされます。その後は新しい方を続けてください。古い方を続けると、もう一度コピーされます。これは Claude Code の動作です。

## 複数のワークスペース

`just in NAME` でワークスペースを選びます。名前は英小文字、数字、`-`、`_` の 1～31 文字で、先頭は英小文字か数字です。先にディレクトリを作成してください。解決後のパスに空白やコロンは使えません。

```bash
mkdir -p ~/projects/abc_ws ~/projects/work_ws
just setup profile abc ~/projects/abc_ws
just setup profile work ~/projects/work_ws separate
just in abc claude
just in work shell
just in abc stop
just in work stop
```

- `just in NAME` には `claude`、`codex`、`agy`、`shell`、`stop`、`mount`、`home`、`herdr`、`sessions`、`mode`、`docker-data` を指定できます。引数は CLI に渡されます。
- profile ごとに専用のコンテナがあります。すべてこの checkout の image を使うため、ビルドは 1 回で済みます。
- `separate` はメモリとログインを、`login` はログインだけを分けます。省略すると新規 profile はホストと共有し、既存 profile は現在のモードを維持します。`shared` で共有に戻せます。
- 設定は `data/profile/NAME/setup.local.toml` にあり、最初は `setup.local.toml` のコピーです。直接編集でき、`just in NAME stop` の後に反映されます。
- ディレクトリやメモリの方式を変えるときは、`just setup profile` をもう一度実行します。`just setup slug` を実行した後は、先に `just in NAME stop`、次に `just setup profile` を実行します。
- profile を削除するには、停止してから `data/profile/NAME/` を削除します。分けたログインとメモリもその中にあります。
- herdr とセッション間のメッセージは checkout の設定が既定値で、profile 独自の設定が優先されます。ホストモードには専用の設定があります。変更が及ぶ各 profile で `just in NAME stop` を実行してください。

## herdr

`just setup herdr on` を実行すると、コンテナ内の agent は起動元の pane の `herdr` を使えるようになり、herdr もそれらを agent として一覧に出します。続けて `just docker stop` を実行し、herdr の pane からコンテナを起動してください。profile ごとに既定値を上書きするには `just in NAME herdr on` または `just in NAME herdr off` を使います。`just setup herdr off` で無効にします。 ホーム全体をマウントすると `~/.config/herdr` の既定のソケットも共有されるため、完全に切断するには `just setup home off` も実行してください。

> [!WARNING]
> 有効にすると、agent はホスト上で pane を開き、すべての pane に入力し、その出力を読めます。コンテナの外で、あなたの権限でホストの任意のコマンドを実行できます。herdr のソケットがあるディレクトリもマウントされます。既定のセッションのディレクトリには、herdr の設定とログ、およびすべての名前付きセッションのソケットが含まれます。

- ホストに実行可能な herdr が必要です。`HERDR_SOCKET_PATH` には専用ディレクトリ内の有効なソケット（例 `$XDG_RUNTIME_DIR/herdr/herdr.sock`）を指定します。ディレクトリ全体がマウントされます。
- herdr は `just run claude`、`just run codex`、`just run agy` と、`just in NAME` で起動した CLI を状態とともに一覧に出します。状態は `working`、承認待ちの `blocked`、`idle`、`done` です。スクリプトでは `herdr agent list`、`herdr agent get`、`herdr agent wait` を使えます。
- コマンド文字列または `just run shell -c` から CLI を識別できる場合、herdr はその CLI 本来の名前を使います。識別できない場合、シェル内で後から起動した CLI には以下のカスタム名が付きます。
- `just run shell` または profile のシェルでは、pane ごとに CLI を 1 つ起動してください。`container-claude`、`container-codex`、`container-agy` の名前で表示されます。起動時と各ターンの終了時に `idle`、作業中に `working` を報告し、終了時に pane を解放します。Claude Code と Codex は `PermissionRequest` で `blocked` を報告します。agy には承認待ちの hook がなく、待機中も作業中と表示されることがあります。
- シェルから起動すると `HERDR_*` を保持し、専用のマウント名前空間でインストール済みの herdr session スクリプトを隠します。共有設定は書き換えません。マウントに失敗すると CLI は元の hook で起動し、状態の更新が止まる場合があります。直接起動では従来の自動認識を維持します。`~/.gemini/config/hooks.json` がないか無効な場合、agy は起動と終了のみを報告します。起動済みの agy server は以前の hook を使い続ける場合があります。
- herdr が開く pane はホストのシェルです。そこからコンテナ内の agent を起動するには、checkout で `just run` を使います。
- コンテナが herdr の外、または別の herdr セッションから起動されていた場合、`just run` はその旨を表示し、herdr なしで CLI を起動します。`just docker stop` を実行してから、その pane で起動してください。herdr を更新した後も同じです。
- herdr を再起動すると、Claude Code と Codex の integration は、コンテナ内ではなくホスト上で会話を再開します。これを防ぐには、herdr の設定ファイルの `[session]` に `resume_agents_on_restore = false` を設定します。

## セッション間のメッセージ

`just setup sessions on` を実行し、続けて `just docker stop` を実行すると、コンテナ内、この checkout の他のコンテナ内、ホスト上の Claude Code セッションが互いを一覧に出し、メッセージを送れるようになります。メモリを分けている場合も同じです。profile ごとに既定値を上書きするには `just in NAME sessions on` または `just in NAME sessions off` を使います。`just setup sessions off` で無効にします。

> [!WARNING]
> 有効にすると、コンテナ内の agent はホスト上のセッションにメッセージを送り、その名前とディレクトリを知ることができます。ホスト上のセッションは、コンテナの外で、自身の権限でそのメッセージに従って動作する可能性があります。

- 他の checkout のコンテナは、そちらでも有効にすると参加します。
- コンテナはホストの `XDG_RUNTIME_DIR` を使います。ホストにない場合、ソケットは `/tmp/cc-socks` にあります。

## ホストモード

`just setup mode host` を実行します。3 つの CLI すべてのログインを分けるには、続けて `just setup memory login` を実行します。その後 `just docker stop` を実行し、選択した CLI にコンテナからログインし直します。`just setup mode container` で以前の設定に戻ります。

| | 元のモード | ホストモード |
| --- | --- | --- |
| ログイン | ホストと共有 | 以前の `memory login` の選択を維持（例 `just setup memory login codex` なら Codex のみ）。未設定なら 3 つとも分ける |
| ネットワークとホスト名 | コンテナ独自 | ホストのもの |
| Docker | 独自の daemon。コンテナは privileged | socket 経由でホストのもの。privileged ではない |
| ファイル | ワークスペースと agent のディレクトリ | ホームディレクトリ全体と `/tmp` |
| [herdr](#herdr)、[セッション間のメッセージ](#セッション間のメッセージ) | オフ | オン |
| ssh-agent、`gh`、ターミナルの色 | ホストのもの | ホストのもの |

> [!WARNING]
> ホストの Docker socket を使えることは、ホストの管理者権限を持つことと同じです。agent は、すべてのファイルを読み書きできるコンテナを起動できます。rootless Docker では、あなた自身の権限だけです。[ホームディレクトリ全体](#ほかのディレクトリをマウントする)、[herdr](#herdr)、[セッション間のメッセージ](#セッション間のメッセージ)のリスクもあります。`/tmp` には `tmux` などほかのプログラムの socket があり、agent はそれを通じてホストでコマンドを実行できます。

- ネットワークを分けるには `just setup mode host no-network` を、Docker をまったく使わない場合は `just setup mode host no-docker` を実行します。2 つの語は同時に指定できます。ほかの項目は、その後に `just setup memory separate`、`just setup home off`、`just setup herdr off`、`just setup sessions off` を使います。`just setup mode host` をもう一度実行しても、変わるのはネットワークと Docker だけです。
- `no-docker` だけではセキュリティ境界になりません。agent は herdr、セッション、ホームディレクトリのファイルを通じて、ホストに影響を与えられます。ほかの人と共有するホストでは、`just setup herdr off`、`just setup sessions off`、`just setup home off` も実行してください。するとコンテナは socket も privileged もホストの `/tmp` も持ちません。`docker` は使えず、rootful Docker では `sudo` も使えません。Codex のサンドボックス内のコマンドは `/proc` を使えないことがあります。例えば `ps` です。
- ワークスペース、ホームディレクトリ、`/tmp` では、`docker run -v` にホストと同じパスを使えます。ほかのディレクトリは `just setup mount` で追加します。ホストのホームディレクトリが `/home/USER` でない場合は、ワークスペースの絶対パスを使ってください。
- コンテナはホストの `docker` と、`docker compose` などの plugin を実行します。credential helper が保存している場合を除き、`~/.docker` のログインを使います。Docker はローカルの socket である必要があり、`DOCKER_HOST` と現在の context で決まります。
- 29.5 より前の rootless Docker、または `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS=false` を設定した rootless Docker は、独自のネットワークを持ちます。`ip addr` は異なり、ホストの `127.0.0.1` のサービスには接続できません。判断できる場合は、`just setup mode host` がその旨を表示します。
- このモードは checkout 自体にだけ適用されます。profile では `just in NAME mode host` を使います。新しい profile は元のモードで始まります。ホストモードは `[network] mode` と `[security] privileged` より優先され、Docker Compose 2.24.4 以降が必要です。

## 設定

`setup.toml` は既定値です。変更は Git が無視する `setup.local.toml` に書き、`just docker setup apply` と `just docker stop` を実行します。次の `just run` から新しい設定が使われます。`[[build.args]]` を変更した場合は、`just docker stop` の前に `just docker build` も実行します。名前を変更するには、先に `just docker stop` を実行し、次に `just docker setup apply` と `just docker build` を実行します。`setup.local.toml` のリストは、`setup.toml` のリスト全体を置き換えます。

rc4 から更新しても削除したマウントは復元されず、独自のマウント元も保持されます。追加対象は `~/.config/gh` のみです。共有時はホストのログイン、分離時は `data/memory/gh` を使います。メモリのパスを独自に設定した場合は追加コマンドだけを表示します。除外するには該当項目を削除し、`setup.local.toml` に `# omit-mount /home/${USER_NAME}/.config/gh` を追加します。ホーム全体をマウントすると引き続きアクセスできます。

| 設定 | 既定値 | 説明 |
| --- | --- | --- |
| `[[image.rules]]` | `ai_agent` | image 名 |
| `[project] name` | `""` | 空の場合、Compose project 名は既定で `<DOCKER_HUB_USER>-ai_agent` |
| `[[volumes]]` | ワークスペースと agent のディレクトリ | マウント。先頭がワークスペースで、`just setup workspace` が書き込む。agent のディレクトリは `just setup memory` が書き込む |
| `[[build.args]]` | 台湾のミラー、`Asia/Taipei` | APT ミラーとタイムゾーン |
| `[network] mode` | `bridge` | rootless Docker で内側の Docker に必要 |
| `[security] privileged` | `true` | 内側の Docker に必要。rootless Docker では CLI にも必要 |

`just setup slug` は checkout の物理パスのハッシュの先頭 12 桁を使い、両方を `ai_agent-<hash>` に設定します。`just setup workspace` を省略すると、`docker_XXX` という checkout では同じ階層の `XXX_ws` を優先します。それ以外は checkout 自体から上に向かって末尾が `_ws` の最も近いディレクトリを探し、なければ checkout を使います。すべての設定は [`.base/README.md`](../.base/README.md) を参照してください。

## Rootless Docker

rootless Docker では、ホストのユーザーがコンテナ内で uid 0 になるため、image の uid 1000 はホストのファイルを使えません。`as-host-user` は user namespace でコマンドを実行し、uid 1000 をホストのユーザーに対応させます。root ではなく、capability もありません。CLI と対話シェルは自動で使います。ほかのコマンドには自分で付けます。

```bash
just docker exec as-host-user python3 script.py
```

この中では `sudo` を使えません。root が必要な場合は `docker exec -it -u root <container> bash` を使います。コンテナ名は `<project>-devel-1` で、`<project>` は `.env.generated` の `PROJECT_NAME` です。

## 更新

まず `setup.local.toml` と `data/` をバックアップします。Git 版は `git pull` を実行します。アーカイブ版は別の場所に展開し、バージョン付きディレクトリの**中身**を隠しファイルも含めて元の checkout にコピーします。新版で削除されたファイルが残る場合があります。次に `just docker build`、`just docker stop`、各 profile の `just in NAME stop` を実行します。

バージョンは [`Dockerfile`](../Dockerfile) で固定され、CLI は自動更新しません。npm のバージョン、または [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) に従って `AGY_URL` と `AGY_SHA512` を変更し、`just docker build` と `just docker stop` を実行します。次の `just run` から新しいバージョンが起動します。

## 削除

`pwd -P` で checkout のパスを確認し、`.env.generated` と各 `data/profile/NAME/.env.generated` の `WS_PATH` を確認します。プロジェクトを checkout の外に移し、ログインとメモリを含む `data/` をバックアップしてから、すべてのコンテナを停止します。

```bash
just docker stop
for dir in data/profile/*; do [ ! -f "$dir/setup.local.toml" ] || just in "${dir##*/}" stop; done
```

永続化した Docker データを削除する場合は、設定と image が残っているうちに各ディレクトリで `just setup docker-data clean DIR` または `just in NAME docker-data clean DIR` を実行します。最後に image を削除します。

```bash
docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
```

checkout を出て、バージョン番号も含めて確認したディレクトリだけを手動で削除します。

次のものはホストに残ります：共有のログインとメモリを含む `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh`、checkout の外にあるプロジェクト、`just`、ビルドした場合は `:test` image、Docker のビルドキャッシュと `test-tools`、`config-gen` image。これらの image は、この組織の他のリポジトリでも使われます。

## 開発とテスト

テストは `test` image のビルド中に実行されます。

```bash
just docker build test
```

[テスト一覧](test/TEST.md) · [ユーザーコマンドと CI カバレッジ](test/COMMANDS.md) · [Changelog](changelog/CHANGELOG.md)

## 制限

- GPU には対応していません。GPU 版は移植していません（[#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)）。
- `agy` を x86_64 版に固定しているため、x86_64 のみ対応します。
- `encrypt_env.sh` で暗号化した API key は、CLI に渡りません。代わりに[ログイン](#ログイン)してください。

## 関連リポジトリ

| リポジトリ | 役割 |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | 組織のコンテナで共有するスクリプト、テスト、CI |
