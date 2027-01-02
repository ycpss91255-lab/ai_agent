# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **[简体中文](README.zh-CN.md)** | **[日本語](README.ja.md)**

在同一个容器中使用 Claude Code、OpenAI Codex 与 Antigravity CLI（`agy`），并共用主机的记忆、设置与登录。

> [!WARNING]
> 这不是沙箱。容器内的 agent 可以读写你的工作区，以及主机的 agent 设置与 hooks，而主机会执行这些 hooks；也可以使用你的 GitHub 登录。容器内有自己的 Docker daemon，所以以 privileged 模式运行；[主机模式](#主机模式)两者都没有，但可以使用主机的 Docker。

## 目录

- [快速开始](#快速开始)
- [集中到一个私有目录](#集中到一个私有目录)
- [登录](#登录)
- [日常使用](#日常使用)
- [在容器接续主机的对话](#在容器接续主机的对话)
- [与主机共用的内容](#与主机共用的内容)
- [挂载更多目录](#挂载更多目录)
- [分开记忆与登录](#分开记忆与登录)
- [多个工作区](#多个工作区)
- [herdr](#herdr)
- [Session 之间的消息](#session-之间的消息)
- [主机模式](#主机模式)
- [设置](#设置)
- [Rootless Docker](#rootless-docker)
- [更新](#更新)
- [清理](#清理)
- [开发与测试](#开发与测试)
- [限制](#限制)
- [相关 repo](#相关-repo)

## 快速开始

**前置条件**

- Linux x86_64 主机，或 WSL 2。
- Docker Engine 与 Compose v2，rootful 或 rootless 都可以。你的账号要有使用 Docker 的权限。
- `git`、`curl`、`bash`、GNU coreutils 与 `flock`（util-linux）。
- 要使用的 CLI 的账号。见[登录](#登录)。

下载 repo。之后的命令都在 checkout 的根目录执行。

```bash
git clone https://github.com/ycpss91255-lab/ai_agent.git
cd ai_agent
```

安装本项目固定版本的 [`just`](https://just.systems)，并把 `export` 那一行加入 shell 的启动文件。如果 `~/.local/bin/just` 已存在，安装程序会显示 `already exists` 并停止；在 `bash -s --` 后面加上 `--force` 可以替换它。

```bash
curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"
export PATH="$HOME/.local/bin:$PATH"
```

为这个 checkout 设置一次，再构建 image。`just setup slug` 让这个 checkout 有自己的 image 与容器名称。`just setup workspace` 指定存放项目的目录；目录必须存在，路径不能有空格或冒号。

```bash
just setup slug
just setup workspace ~/projects
just docker build
```

启动 agent，或在容器中打开 shell。第一个命令会同时启动容器。

```bash
just run claude
just run codex
just run agy
just run shell
```

## 集中到一个私有目录

在多人共用、使用本机 rootful Docker 的主机上，请准备新的私有目录和 Bash、`python3`，直接在该目录内克隆仓库。进入仓库后，**安装前**先在专用 shell 执行 `source script/local/one-directory.sh ..`，再安装 `just`。每个新 shell 都要重新执行，跳过修改启动文件的步骤。这会更改 `HOME`，停用历史记录保存，并断开这个 shell 与 ssh-agent、herdr 的连接。退出 shell 即可恢复。

按上面的步骤安装和设置。先创建 `~/projects`，选好工作区后，在构建前执行 `just setup memory separate` 和 `just check ..`。任何一步失败就停下来。所有工作区和额外挂载都要放在指定目录内。

主机写入位置，均相对于私有目录

- 安装程序 — `home/.local/bin/just`
- Docker CLI 与 buildx — `home/.docker/`, `home/.docker/buildx/`
- 临时文件和运行时 socket — `tmp/`, `run/`
- 主目录、XDG 设置、缓存和状态 — `home/`
- 仓库、生成的设置、日志和独立记忆 — `ai_agent/`, `ai_agent/data/memory/`
- 项目 — `home/projects/`

**例外**是 Docker daemon 管理的镜像、容器层、卷、构建缓存和容器日志。检查会单独列出 daemon 报告的数据目录，不计入失败。本项目无法移动这些数据。如果规定也涵盖这些项目，请先由管理员确认 daemon 设置。

`just check ..` 列出设置、仓库和各配置文件计划和运行中的 bind 挂载来源，包括只读挂载。会解析符号链接，路径越界或无法完成检查时返回非零。此模式下 `just run` 会在进入容器前检查。特权容器无法提供安全隔离，请只使用可信的文件，并避免同时更改。 启动时只检查本次配置。工作区位于容器家目录下时，挂入私有家目录会遮住工作区，请用 `just setup home off`。

在这个 shell 中，`just setup mode host` 会请求挂载主机 Docker socket 和 `/tmp`。检查会列出越界路径并阻止启动。用 `just setup mode container` 恢复之前的设置。主机模式即使加上 `no-docker` 也不使用 `docker-data`。

用 `just check .. --watch DIR -- COMMAND` 指定观察目录和命令，对比运行前后的文件。指定范围内的越界变更会列出并使检查失败。CI 从安装到清理都观察临时主目录。快照看不到中途创建又删除的文件和观察范围外的更改，也会计入其他程序的更改。硬链接和嵌套文件系统须另行确认。 观察目录必须在允许目录之外。此项 CI 检查只对三个 CLI 执行 `--version`。

## 登录

已在主机登录的 CLI，容器会使用同一份登录。还没登录时，可以在主机登录，或从容器登录。每个命令都会显示网址；用任何浏览器打开，再按提示操作。

```bash
just run claude auth login
just run codex login --device-auth
just run agy login --no-browser
```

登录存在容器之外，所以 `just docker stop` 之后仍保留：

| CLI | 存储位置 |
| --- | --- |
| Claude Code | `~/.claude/.credentials.json` |
| Codex | `~/.codex/auth.json` |
| `agy` | `~/.gemini/antigravity-cli/` |

使用[分开的记忆](#分开记忆与登录)时，相同的文件在 checkout 的 `data/memory/`。

## 日常使用

参数会传给 CLI，并返回它的退出码。agent 从工作区目录开始运行。可以同时打开多个终端，它们共用一个容器；容器会持续运行，直到你停止它。主机或 Docker 重新启动后，再执行 `just run` 就会重新创建容器。

```bash
just run claude --version
just run shell
just docker stop
```

需要的命令只有这些：

| 命令 | 结果 |
| --- | --- |
| `just run claude`、`just run codex`、`just run agy` | 启动 CLI；容器没有运行时一并启动 |
| `just run shell` | 在容器中打开 shell；容器没有运行时一并启动 |
| `just docker stop` | 停止并移除容器；共用目录以外的文件会丢失 |
| `just docker build` | 更新后重新构建 image；运行中的容器在 `just docker stop` 之前仍使用旧的 |

- 其他都是可选的：[分开记忆](#分开记忆与登录)、[多个工作区](#多个工作区)、[主机模式](#主机模式)与[设置](#设置)。
- 用 `just run "cd ~/projects/my-project && claude -r"` 在容器内以 Bash 执行整串命令。若有变量或命令替换，外层请用单引号，避免主机的 shell 提前展开。找不到目录时，先确认路径，必要时执行 `just setup mount DIR` 和 `just docker stop`。
- 启用 herdr 时，主机进程会采用命令中第一个可识别的 `claude`、`codex` 或 `agy` 名称，即使 Bash 最后跳过该命令也一样。都识别不到时，herdr 的行为与 `just run shell` 相同。
- 每个 agent 各用一个终端或 SSH 连接。把主仓库和三个 Git worktree 都放在工作区内，在各 shell 切换到不同 worktree，各用自己的分支。即使记忆分开，三个进程仍共用设置与登录。[实测与限制](test/TEST.md#concurrent-clis)涵盖三个 Claude Code 或三个 Codex 同时工作。`agy` 只测到登录前。
- 先退出 CLI 或 shell，再关闭终端。否则它会继续在容器中运行，直到 `just docker stop`。
- 在 [herdr](https://herdr.dev) 的 pane 中，使用同样的 `just run` 命令。要让 agent 也能使用 herdr，请见 [herdr](#herdr)。

## 在容器接续主机的对话

等主机上的工作完成并退出 CLI。执行 `just run shell`，再用 `cd my-project` 回到原项目的相同绝对路径。执行 `claude --resume` 或 `codex resume` 选择对话。只能接续已保存的历史，运行中的工具与终端状态会留在主机。

`shared` 与 `memory login` 共用历史，`mode host` 默认也共用。`memory separate` 默认看不到主机历史。接续对话不必开启 herdr、`sessions on` 或挂入整个家目录。

## 与主机共用的内容

| 主机 | 容器 | 模式 |
| --- | --- | --- |
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh` | 主目录下的相同路径 | 可读写；不存在时会创建 |
| 工作区 | 相同的绝对路径，以及 `~/work` | 可读写 |
| `~/.config/ccstatusline` | 主目录下的相同路径 | 可读写；存在时才挂载 |
| `SSH_AUTH_SOCK` 的 ssh-agent | 相同路径 | 正在运行时才带入 |
| Claude Code 的 session 列表与 socket | `~/.claude/sessions` 与 `$XDG_RUNTIME_DIR/cc-socks` | 可读写；执行 `just setup sessions on` 后才带入 socket |
| herdr 与它的 socket | `/usr/local/bin/herdr`；socket 为相同路径 | 只读；执行 `just setup herdr on` 后才带入 |
| `~/.claude.json`、`~/.gitconfig` | 相同路径 | 创建容器时复制 |

- agent 以绝对路径查找记忆、信任设置与历史，所以工作区保留主机的路径。在 `~/work` 启动的 CLI 会切换过去；rootless Docker 下，shell 也会。
- 在容器内更新的 token，主机也会同步更新。
- 容器内对 `~/.claude.json` 与 `~/.gitconfig` 的修改不会写回主机。
- `gh` 与使用 HTTPS 的 Git 会使用主机的 GitHub 登录，所以 agent 能以你的权限 push 与开 PR。如果 `gh` 的 token 存在系统 keyring，容器无法读取，`just run` 会在启动容器时提示。要共用登录，请在主机执行 `gh auth login --insecure-storage`。之后 token 会以明文存在 `~/.config/gh/hosts.yml`。
- SSH 使用主机的 ssh-agent，所以 agent 可以使用其中所有的密钥。除非你[挂载密钥文件](#挂载更多目录)，否则不共用；容器有自己的 `~/.ssh/known_hosts`。不想带入时，以 `SSH_AUTH_SOCK= just run shell` 启动容器。主机的 ssh-agent 重新启动，或 `SSH_AUTH_SOCK` 改变（例如重新以 SSH 登录主机）时，请先执行 `just docker stop`。
- 第一次以 SSH 连接到某台服务器时，会要求确认它的密钥，所以没有终端时会失败；请先在 `just run shell` 中连接一次。`user.signingkey` 是密钥文件的路径时，Git 无法签名；请改用 `key::<public key>`。
- 容器内的 Codex 不会自动启动后台 daemon。不要在容器内执行 `codex agents`、`codex app-server daemon` 或 `codex remote-control`：它们会启动 daemon，而 daemon 的状态放在 `~/.codex`，会覆盖主机 daemon 的状态。请改用 `codex agents --no-daemon`，或在 Codex 中按 `←`。

## 挂载更多目录

要让 agent 使用主机的其他目录，就指定它，例如 `just setup mount ~/.ssh`。要挂载整个主目录，执行 `just setup home`。接着执行 `just docker stop`。两者默认都不启用。

- **挂载主目录后，agent 可以读取和修改你所有的密钥、密码与个人文件**，也包含主机会执行的文件，例如 `~/.bashrc`。
- 目录保留相同的绝对路径，可读写。要换路径或设为只读，使用 `just setup mount DIR TARGET ro`；`TARGET` 是绝对路径。只读可以避免误写，但不是安全边界：agent 可以在 privileged 容器中用 `sudo` 把挂载改成可写。
- `just setup mount` 只列出额外挂载及已启用的整个家目录挂载。`just setup mount DIR off` 与 `just setup home off` 取消挂载，保留文件。
- `DIR` 必须存在。同一目标的新挂载会取代旧挂载。目标不能是容器家目录或其上层。嵌套挂载缺少挂载点时，启动可能失败。
- profile 使用 `just in NAME mount` 与 `just in NAME home`。新的 profile 一开始沿用 checkout 指定的目录，但不沿用主目录。

挂载主目录时：

- `~/.claude.json`、`~/.gitconfig` 与 `~/.ssh` 是主机的文件，不是副本，所以修改会写回主机。工作区只在它的绝对路径，不在 `~/work`。
- [分开记忆与登录](#分开记忆与登录)仍然有效：分开的目录会盖住主机的目录。
- Bash 会根据启动方式读取主机的 `~/.bashrc` 或 `~/.profile` 等配置文件。即使这些文件把 `~/.local/bin` 排在最前面，直接启动、执行整串命令或在 shell 中输入的 `claude`、`codex` 与 `agy` 都使用 image 固定的版本。其他主机工具仍在搜索路径中。Bash 读取配置后会还原容器的 `DOCKER_HOST`，让 Docker 连接内层 daemon，主机模式则使用选定的主机 socket。
- 内层 Docker 不使用 `~/.docker`，因为其中的 context 与 credential helper 属于主机；`DOCKER_CONFIG` 会指向别处。`GIT_CONFIG_*` 变量会加上 image 的 `gh`，因为 `~/.gitconfig` 中 `gh` 的路径在容器内可能不存在。
- 容器检测不到 Wi-Fi 名称或 VPN，所以 `~/.ssh/config` 中检查它们的 `Match exec` 规则不会生效。请在这些规则之前加上容器用的固定规则，以 `Match host NAME exec "test -e /.dockerenv"` 开头。
- 需要 Docker Compose 2.24.4 以上。

### 保留内层 Docker 的镜像和构建缓存

默认移除容器时，内层 Docker 的数据也会消失。用 `just setup docker-data DIR` 选择已有的本地目录，再运行 `just docker stop`。下次运行 `just run shell` 时会把 `DIR/ai-agent-default` 挂载到 `/var/lib/docker`。使用 profile 时请运行 `just in NAME docker-data DIR` 和 `just in NAME stop`，数据会存放在 `DIR/ai-agent-profile-NAME`。

- 请用私有目录，文件系统须支持 `overlay2`，例如 ext4。请避免使用网络存储。overlay 或 BuildKit 只读挂载失败或其他实例持有锁时会停止启动。rootful 和 rootless Docker 请分开存放。容器设有 `DOCKER_HOST` 时会跳过此挂载。
- **每个 checkout 请使用不同的 `DIR`。两个 checkout 指定相同的 `DIR` 会共用 Docker 数据，在任一边运行 `clean` 都会删除两边的镜像和卷。**
- 用 `just setup docker-data` 查看选择。`just setup docker-data off` 在下次停止后禁用挂载并保留文件。已有镜像不会自动迁移。
- 若要**删除内层 Docker 的所有数据**，包括卷和属于 root 或 subuid 的文件，请先停止容器，在禁用设置或移除镜像前运行 `just setup docker-data clean DIR` 或 `just in NAME docker-data clean DIR`。只会清空选定的子目录，并保留标记文件。

## 分开记忆与登录

容器默认与主机共用记忆、设置与登录。要让这个 checkout 与主机分开：

```bash
just setup memory separate
just docker stop
```

- 只有标准来源会自动切换。请检查警告列出的目录，这些目录沿用自定义的 `[[volumes]]` 来源或 `just setup mount` 的额外挂载，可能仍共用登录与历史。
- 之后 agent 使用 checkout 中 Git 忽略的 `data/memory/`。请从容器重新登录。
- 默认启动容器时不会在主机家目录创建 agent 与 GitHub CLI 的目录。若启用 `just setup sessions on`，启动时仍会按需创建 `~/.claude/sessions`。
- 用 `just setup home` 或 `just in NAME home` 挂载整个家目录时，启动容器会在主机补齐缺少的 agent 与 GitHub CLI 目录，作为挂载点。
- 不会复制主机的记忆、设置或登录，包含 GitHub 的登录。agent 需要时，在 `just run shell` 中执行 `gh auth login`。状态栏使用默认设置。仍会带入 ssh-agent。这不是沙箱：agent 仍可使用工作区的所有文件。
- 执行 `just setup memory shared`，再执行 `just docker stop`，就会切回共用。两个命令都不会删除文件。

要使用另一个账号，但沿用主机的记忆、设置与历史，请执行 `just setup memory login`，再执行 `just docker stop`。只有登录会分开。要指定 CLI 时，加上名称：`just setup memory login codex`。

- 请从容器重新登录。登录存放在 `data/login/`；在容器登录或登出，不会改变主机的登录。这只是分开存放，并未隐藏：agent 仍可读取主机的登录。
- 主机还没有的设置、记忆与历史，会创建在主机。其他新增的最上层文件与目录，会留在 `data/login/`；主机之后新增的，要执行 `just docker stop` 后才会出现。若同名，重启后仍优先使用 `data/login/` 中的文件或非空目录。处理冲突前请先备份双方数据。
- 其他登录仍使用主机的：`gh`，以及共用设置中的 token，例如 `~/.claude/settings.json` 的 `apiKeyHelper` 或 `env`。有这种 token 时，Claude Code 可能仍使用主机的账号。
- `~/.claude.json` 只复制一次，不含账号。之后任何一边对它的变更，例如 `claude mcp add --scope user`，都不会传到另一边。
- 要归档 Codex 对话，请在 `just run shell` 中使用 `codex archive` 命令。在 Codex 界面中归档只会失败，对话不受影响。
- 主机的 `~/.codex/config.toml` 设置 `cli_auth_credentials_store = "keyring"` 时，无法从容器登录 Codex。请改成 `"auto"`：容器会使用文件，主机仍使用 keyring。
- 使用另一个账号执行 `claude -r` 时，会要求确认，并把对话复制成新的 session。之后请接续新的；接续旧的会再复制一次。这是 Claude Code 的行为。

## 多个工作区

用 `just in NAME` 选择工作区。名称限 1–31 个小写英文字母、数字、`-` 或 `_`，以字母或数字开头。请先创建目录，解析后的路径不得含空白或冒号。

```bash
mkdir -p ~/projects/abc_ws ~/projects/work_ws
just setup profile abc ~/projects/abc_ws
just setup profile work ~/projects/work_ws separate
just in abc claude
just in work shell
just in abc stop
just in work stop
```

- `just in NAME` 可以接 `claude`、`codex`、`agy`、`shell`、`stop`、`mount`、`home`、`herdr`、`sessions`、`mode`、`docker-data`。参数会传给 CLI。
- 每个 profile 有自己的容器，全部使用这个 checkout 的 image，所以只要构建一次。
- `separate` 分开记忆与登录，`login` 只分开登录。省略模式时，新 profile 与主机共用，已有 profile 保留原模式。加上 `shared` 可改回共用。
- 设置在 `data/profile/NAME/setup.local.toml`，一开始是 `setup.local.toml` 的副本。可以直接编辑，执行 `just in NAME stop` 后生效。
- 要更换目录或记忆的方式，就再执行一次 `just setup profile`。执行过 `just setup slug` 时，先执行 `just in NAME stop`，再执行 `just setup profile`。
- 要移除 profile，先停止它，再删除 `data/profile/NAME/`。分开的登录与记忆也在里面。
- herdr 与 session 消息以 checkout 的开关为默认值，profile 自己的设置优先。主机模式另有自己的开关。每个受影响的 profile 都要执行 `just in NAME stop`。

## herdr

执行 `just setup herdr on` 后，容器中的 agent 可以使用启动它的 pane 的 `herdr`，herdr 也会把它们列为 agent。接着执行 `just docker stop`，再从 herdr 的 pane 启动容器。单个 profile 可覆盖默认值，使用 `just in NAME herdr on` 或 `just in NAME herdr off`。`just setup herdr off` 可以关闭。 挂入整个家目录会一并挂入 `~/.config/herdr` 下的默认 socket，只关闭 herdr 仍可连接，请一并执行 `just setup home off`。

> [!WARNING]
> 开启后，agent 可以在主机上打开 pane、对每个 pane 输入并读取其输出。它们能以你的身份在主机上、容器之外执行任何命令。herdr 的 socket 所在目录也会挂入；默认 session 的目录包含 herdr 的设置与 log，以及所有具名 session 的 socket。

- 主机需有可执行的 herdr。`HERDR_SOCKET_PATH` 须指向专用目录内有效的 socket，例如 `$XDG_RUNTIME_DIR/herdr/herdr.sock`。容器会挂入整个目录。
- herdr 会列出 `just run claude`、`just run codex`、`just run agy`，以及 `just in NAME` 启动的 CLI，并显示状态：`working`；`blocked` 表示 agent 正在等待批准；`idle` 或 `done`。脚本可使用 `herdr agent list`、`herdr agent get` 或 `herdr agent wait`。
- 整串命令或 `just run shell -c` 如果能识别 CLI，herdr 会使用原生名称。如果未识别出 CLI，之后在 shell 中启动的 CLI 会使用下列自定义名称。
- 在 `just run shell` 或 profile 的 shell 中，每个 pane 启动一个 CLI。名称为 `container-claude`、`container-codex` 或 `container-agy`。启动时及每轮结束上报 `idle`，工作时上报 `working`，退出时释放 pane。Claude Code 和 Codex 收到 `PermissionRequest` 时上报 `blocked`。agy 没有等待批准的 hook，等待时仍可能显示工作中。
- 从 shell 启动时保留 `HERDR_*`，只在独立挂载空间屏蔽已安装的 herdr session 脚本，不改写共享配置。如果挂载失败，CLI 会沿用原来的 hook，状态可能停止更新。直接启动保持原生识别。如果 `~/.gemini/config/hooks.json` 不存在或格式错误，agy 仅上报启动与退出。已在运行的 agy server 可能沿用先前的 hook。
- herdr 打开的 pane 是主机上的 shell。要从那里启动容器中的 agent，请在 checkout 中使用 `just run`。
- 容器若在 herdr 之外或从另一个 herdr session 启动，`just run` 会提示，并在没有 herdr 的情况下启动 CLI。请执行 `just docker stop`，再从该 pane 启动。herdr 更新后也要这样做。
- herdr 重新启动时，它的 Claude Code 与 Codex integration 会在主机上继续对话，而不是在容器中。若不要这样，请在 herdr 配置文件的 `[session]` 下设置 `resume_agents_on_restore = false`。

## Session 之间的消息

执行 `just setup sessions on`，再执行 `just docker stop` 后，容器中、此 checkout 的其他容器中与主机上的 Claude Code session 可以互相列出并发送消息，记忆分开时也可以。单个 profile 可覆盖默认值，使用 `just in NAME sessions on` 或 `just in NAME sessions off`。`just setup sessions off` 可以关闭。

> [!WARNING]
> 开启后，容器中的 agent 可以发消息给你在主机上的 session，并得知它们的名称与目录。主机上的 session 可能按消息行动，使用的是它自己的权限，而且在容器之外。

- 其他 checkout 的容器，也要在那里开启后才会加入。
- 容器使用主机的 `XDG_RUNTIME_DIR`。主机没有设置时，socket 在 `/tmp/cc-socks`。

## 主机模式

执行 `just setup mode host`。若要分开全部三个 CLI 的登录，接着执行 `just setup memory login`。再执行 `just docker stop`，从容器重新登录选中的 CLI。`just setup mode container` 会还原先前的设置。

| | 原本的模式 | 主机模式 |
| --- | --- | --- |
| 登录 | 与主机共用 | 保留先前的 `memory login` 选择（例如 `just setup memory login codex` 只分开 Codex），未选过才默认分开三者 |
| 网络与主机名 | 容器自己的 | 主机的 |
| Docker | 自己的 daemon，容器使用 privileged | 通过 socket 使用主机的；不使用 privileged |
| 文件 | 工作区与 agent 目录 | 整个主目录与 `/tmp` |
| [herdr](#herdr)、[session 之间的消息](#session-之间的消息) | 关闭 | 开启 |
| ssh-agent、`gh`、终端颜色 | 主机的 | 主机的 |

> [!WARNING]
> 能使用主机的 Docker socket，就等于有主机的管理权限：agent 可以启动一个能读取和修改所有文件的容器。rootless Docker 下，则只有你自己的权限。[整个主目录](#挂载更多目录)、[herdr](#herdr) 与 [session 之间的消息](#session-之间的消息)的风险也同样存在；`/tmp` 中有其他程序的 socket，例如 `tmux`，agent 可以通过它们在主机上执行命令。

- 不共用网络时，执行 `just setup mode host no-network`。完全不使用 Docker 时，执行 `just setup mode host no-docker`。两个词可以一起使用。其他项目则在之后使用 `just setup memory separate`、`just setup home off`、`just setup herdr off` 与 `just setup sessions off`。再执行一次 `just setup mode host`，只会改变网络与 Docker。
- 只有 `no-docker` 不是安全边界：agent 仍可通过 herdr、session 与主目录中的文件影响主机。主机与其他人共用时，还要执行 `just setup herdr off`、`just setup sessions off` 与 `just setup home off`。此时容器没有 socket 与 privileged，也没有主机的 `/tmp`。不能使用 `docker`；rootful Docker 下也不能使用 `sudo`；Codex 沙箱中的命令可能无法使用 `/proc`，例如 `ps`。
- 在工作区、主目录与 `/tmp` 中，`docker run -v` 使用的路径与主机相同。其他目录以 `just setup mount` 加入。主机的主目录不是 `/home/USER` 时，请改用工作区的绝对路径。
- 容器执行主机的 `docker` 与它的 plugin，例如 `docker compose`。除非登录由 credential helper 保存，否则会使用 `~/.docker` 的登录。Docker 必须是本机的 socket，由 `DOCKER_HOST` 与当前的 context 决定。
- rootless Docker 早于 29.5，或设置了 `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS=false` 时，有自己的网络：`ip addr` 不同，也连不到主机 `127.0.0.1` 的服务。能够判断时，`just setup mode host` 会提示。
- 这个模式只用在 checkout 本身。profile 使用 `just in NAME mode host`。新的 profile 一开始是原本的模式。主机模式会取代 `[network] mode` 与 `[security] privileged`，并需要 Docker Compose 2.24.4 以上。

## 设置

`setup.toml` 是默认值。把你的修改放在 Git 忽略的 `setup.local.toml`，再执行 `just docker setup apply` 与 `just docker stop`。下一次 `just run` 就会使用新的设置。修改 `[[build.args]]` 时，还要在 `just docker stop` 之前执行 `just docker build`。要修改名称，先执行 `just docker stop`，再执行 `just docker setup apply` 与 `just docker build`。`setup.local.toml` 中的列表会取代 `setup.toml` 的整份列表。

从 rc4 升级会保留已移除的挂载和自定义来源。只补新增的 `~/.config/gh`。共用记忆使用主机登录，独立记忆使用 `data/memory/gh`。自定义记忆路径时只提示添加命令。要排除这项新挂载，删除该项并在 `setup.local.toml` 加上 `# omit-mount /home/${USER_NAME}/.config/gh`。挂入整个家目录仍可访问它。

| 设置 | 默认值 | 说明 |
| --- | --- | --- |
| `[[image.rules]]` | `ai_agent` | image 名称 |
| `[project] name` | `""` | 留空时，Compose project 默认为 `<DOCKER_HUB_USER>-ai_agent` |
| `[[volumes]]` | 工作区与 agent 目录 | 挂载；第一项是工作区，由 `just setup workspace` 写入；agent 目录由 `just setup memory` 写入 |
| `[[build.args]]` | 台湾的镜像站、`Asia/Taipei` | APT 镜像站与时区 |
| `[network] mode` | `bridge` | rootless Docker 下，内层 Docker 需要这个设置 |
| `[security] privileged` | `true` | 内层 Docker 需要这个设置；rootless Docker 下，CLI 也需要 |

`just setup slug` 以 checkout 实际绝对路径的哈希前 12 位将两者命名为 `ai_agent-<hash>`。未执行 `just setup workspace` 时，名为 `docker_XXX` 的 checkout 优先用同层的 `XXX_ws`。否则从 checkout 本身往上找最近以 `_ws` 结尾的目录，找不到就用 checkout。所有设置见 [`.base/README.md`](../.base/README.md)。

## Rootless Docker

在 rootless Docker 下，主机用户在容器内是 uid 0，所以 image 的 uid 1000 不能使用主机的文件。`as-host-user` 在 user namespace 中执行命令，把 uid 1000 映射到主机用户，不是 root，也没有 capability。CLI 与交互式 shell 会自动使用它；其他命令要自己加上：

```bash
just docker exec as-host-user python3 script.py
```

其中不能使用 `sudo`。需要 root 时，使用 `docker exec -it -u root <container> bash`。容器名称是 `<project>-devel-1`，`<project>` 是 `.env.generated` 中的 `PROJECT_NAME`。

## 更新

先备份 `setup.local.toml` 与 `data/`。Git 版执行 `git pull`。压缩包版请解压到别处，将版本目录的**内容**（含隐藏文件）复制到原 checkout。新版移除的旧文件可能残留。再依次执行 `just docker build`、`just docker stop`，每个 profile 另执行 `just in NAME stop`。

版本固定在 [`Dockerfile`](../Dockerfile)，CLI 不会自行更新。修改 npm 的版本，或依 [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) 修改 `AGY_URL` 与 `AGY_SHA512`，再执行 `just docker build` 与 `just docker stop`。下一次 `just run` 就会启动新版本。

## 清理

用 `pwd -P` 确认 checkout 路径，查看 `.env.generated` 和各 `data/profile/NAME/.env.generated` 中的 `WS_PATH`。将项目移出 checkout，备份 `data/`（含登录与记忆），再停止所有容器。

```bash
just docker stop
for dir in data/profile/*; do [ ! -f "$dir/setup.local.toml" ] || just in "${dir##*/}" stop; done
```

若要删除持久化的 Docker 数据，趁设置与 image 还在，对各自选用的目录执行 `just setup docker-data clean DIR` 或 `just in NAME docker-data clean DIR`。最后移除 image。

```bash
docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
```

离开 checkout，手动删除刚才确认的目录，注意名称中的版本号。

这些会留在主机上：含有共用登录与记忆的 `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh`，checkout 以外的项目，`just`，构建过的 `:test` image，以及 Docker 的构建缓存与 `test-tools`、`config-gen` image；这个组织的其他 repo 也会使用它们。

## 开发与测试

构建 `test` image 时会执行测试。

```bash
just docker build test
```

[测试列表](test/TEST.md) · [用户命令与 CI 覆盖](test/COMMANDS.md) · [Changelog](changelog/CHANGELOG.md)

## 限制

- 不支持 GPU：GPU 版没有移植（[#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)）。
- 只支持 x86_64，因为 `agy` 固定使用该平台的版本。
- 以 `encrypt_env.sh` 加密的 API key 不会传给 CLI。请改用[登录](#登录)。

## 相关 repo

| Repo | 用途 |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | 组织内容器共用的脚本、测试与 CI |
