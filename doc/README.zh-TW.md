# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](../LICENSE)

**[English](../README.md)** | **[繁體中文](README.zh-TW.md)** | **[简体中文](README.zh-CN.md)** | **[日本語](README.ja.md)**

在同一個容器中使用 Claude Code、OpenAI Codex 與 Antigravity CLI（`agy`），並共用主機的記憶、設定與登入。

> [!WARNING]
> 這不是沙箱。容器內的 agent 可以讀寫你的工作區，以及主機的 agent 設定與 hooks，而主機會執行這些 hooks；也可以使用你的 GitHub 登入。容器內有自己的 Docker daemon，因此以 privileged 模式執行；[主機模式](#主機模式)兩者都沒有，但可以使用主機的 Docker。

## 目錄

- [快速開始](#快速開始)
- [集中到一個私人目錄](#集中到一個私人目錄)
- [登入](#登入)
- [日常使用](#日常使用)
- [在容器接續主機的對話](#在容器接續主機的對話)
- [與主機共用的內容](#與主機共用的內容)
- [掛入更多目錄](#掛入更多目錄)
- [分開記憶與登入](#分開記憶與登入)
- [多個工作區](#多個工作區)
- [herdr](#herdr)
- [Session 之間的訊息](#session-之間的訊息)
- [主機模式](#主機模式)
- [設定](#設定)
- [Rootless Docker](#rootless-docker)
- [更新](#更新)
- [清理](#清理)
- [開發與測試](#開發與測試)
- [限制](#限制)
- [相關 repo](#相關-repo)

## 快速開始

**前置條件**

- Linux x86_64 主機，或 WSL 2。
- Docker Engine 與 Compose v2，rootful 或 rootless 都可以。你的帳號要有使用 Docker 的權限。
- `git`、`curl`、`bash`、GNU coreutils 與 `flock`（util-linux）。
- 要使用的 CLI 的帳號。見[登入](#登入)。

下載 repo。之後的指令都在 checkout 的根目錄執行。

```bash
git clone https://github.com/ycpss91255-lab/ai_agent.git
cd ai_agent
```

安裝本專案固定版本的 [`just`](https://just.systems)，並把 `export` 那一行加入 shell 的啟動檔。如果 `~/.local/bin/just` 已存在，安裝程式會顯示 `already exists` 並停止；在 `bash -s --` 後面加上 `--force` 可以取代它。

```bash
curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"
export PATH="$HOME/.local/bin:$PATH"
```

為這個 checkout 設定一次，再建置 image。`just setup slug` 讓這個 checkout 有自己的 image 與容器名稱。`just setup workspace` 指定放置專案的目錄；目錄必須存在，路徑不能有空白或冒號。

```bash
just setup slug
just setup workspace ~/projects
just docker build
```

啟動 agent，或在容器中開啟 shell。第一個指令會同時啟動容器。

```bash
just run claude
just run codex
just run agy
just run shell
```

## 集中到一個私人目錄

在多人共用、使用本機 rootful Docker 的主機上，請準備新的私人目錄和 Bash、`python3`，直接在該目錄內複製儲存庫。進入儲存庫後，**安裝前**先在專用 shell 執行 `source script/local/one-directory.sh ..`，再安裝 `just`。每個新 shell 都要重新執行，略過修改啟動檔的步驟。這會變更 `HOME`，停用歷史紀錄儲存，並中斷這個 shell 與 ssh-agent、herdr 的連線。離開 shell 即可恢復。

依上方步驟安裝與設定。先建立 `~/projects`，選好工作區後，在建置前執行 `just setup memory separate` 和 `just check ..`。任何一步失敗就停下來。所有工作區和額外掛載都要放在指定目錄內。

主機寫入位置，皆相對於私人目錄

- 安裝程式 — `home/.local/bin/just`
- Docker CLI 與 buildx — `home/.docker/`, `home/.docker/buildx/`
- 暫存檔和執行期 socket — `tmp/`, `run/`
- 家目錄、XDG 設定、快取與狀態 — `home/`
- 儲存庫、產生的設定、紀錄與獨立記憶 — `ai_agent/`, `ai_agent/data/memory/`
- 專案 — `home/projects/`

**例外**是 Docker daemon 管理的映像、容器層、磁碟區、建置快取與容器紀錄。檢查會單獨列出 daemon 回報的資料目錄，不計入失敗。本專案無法移動這些資料。若規定也涵蓋這些項目，請先由管理員確認 daemon 設定。

`just check ..` 列出設定、儲存庫和各設定檔預定與執行中的 bind 掛載來源，包含唯讀掛載。會解析符號連結，路徑越界或無法完成檢查時回傳非零。此模式下 `just run` 會在進入容器前檢查。特權容器無法提供安全隔離，請只使用可信任的檔案，並避免同時更動。 啟動時只檢查本次設定。工作區位於容器家目錄下時，掛入私人家目錄會遮住工作區，請用 `just setup home off`。

在這個 shell 中，`just setup mode host` 會要求掛載主機 Docker socket 與 `/tmp`。檢查會列出越界路徑並阻止啟動。用 `just setup mode container` 還原先前設定。主機模式即使加上 `no-docker` 也不使用 `docker-data`。

用 `just check .. --watch DIR -- COMMAND` 指定觀察目錄與指令，比對執行前後的檔案。指定範圍內的越界變更會列出並使檢查失敗。CI 從安裝到清理都觀察拋棄式家目錄。快照看不到中途建立又刪除的檔案和觀察範圍外的變更，也會計入其他程式的變更。硬連結與巢狀檔案系統須另行確認。 觀察目錄必須在允許目錄之外。此項 CI 檢查只對三個 CLI 執行 `--version`。

## 登入

已在主機登入的 CLI，容器會使用同一份登入。還沒登入時，可以在主機登入，或從容器登入。每個指令都會顯示網址；用任何瀏覽器開啟，再依指示操作。

```bash
just run claude auth login
just run codex login --device-auth
just run agy login --no-browser
```

登入存在容器之外，所以 `just docker stop` 之後仍保留：

| CLI | 儲存位置 |
| --- | --- |
| Claude Code | `~/.claude/.credentials.json` |
| Codex | `~/.codex/auth.json` |
| `agy` | `~/.gemini/antigravity-cli/` |

使用[分開的記憶](#分開記憶與登入)時，相同的檔案在 checkout 的 `data/memory/`。

## 日常使用

參數會傳給 CLI，並傳回它的退出碼。agent 從工作區目錄開始執行。可以同時開多個終端機，它們共用一個容器；容器會持續執行，直到你停止它。主機或 Docker 重新啟動後，再執行 `just run` 就會重新建立容器。

```bash
just run claude --version
just run shell
just docker stop
```

需要的指令只有這些：

| 指令 | 結果 |
| --- | --- |
| `just run claude`、`just run codex`、`just run agy` | 啟動 CLI；容器沒有執行時一併啟動 |
| `just run shell` | 在容器中開啟 shell；容器沒有執行時一併啟動 |
| `just docker stop` | 停止並移除容器；共用目錄以外的檔案會消失 |
| `just docker build` | 更新後重新建置 image；執行中的容器在 `just docker stop` 之前仍使用舊的 |

- 其他都是選用：[分開記憶](#分開記憶與登入)、[多個工作區](#多個工作區)、[主機模式](#主機模式)與[設定](#設定)。
- 用 `just run "cd ~/projects/my-project && claude -r"` 在容器內以 Bash 執行整串指令。若有變數或命令替換，外層請用單引號，避免主機的 shell 先展開。找不到目錄時，先確認路徑，必要時執行 `just setup mount DIR` 和 `just docker stop`。
- 啟用 herdr 時，主機程序會採用指令中第一個可辨識的 `claude`、`codex` 或 `agy` 名稱，即使 Bash 最後跳過該指令也一樣。都辨識不到時，herdr 的行為與 `just run shell` 相同。
- 每個 agent 各用一個終端機或 SSH 連線。把主儲存庫和三個 Git worktree 都放在工作區內，在各 shell 切換到不同 worktree，各用自己的分支。即使記憶分開，三個程序仍共用設定與登入。[實測與限制](test/TEST.md#concurrent-clis)涵蓋三個 Claude Code 或三個 Codex 同時工作。`agy` 只測到登入前。
- 先離開 CLI 或 shell，再關閉終端機。否則它會繼續在容器中執行，直到 `just docker stop`。
- 在 [herdr](https://herdr.dev) 的 pane 中，使用同樣的 `just run` 指令。要讓 agent 也能使用 herdr，請見 [herdr](#herdr)。

## 在容器接續主機的對話

等主機上的工作完成並退出 CLI。執行 `just run shell`，再用 `cd my-project` 回到原專案的相同絕對路徑。執行 `claude --resume` 或 `codex resume` 選取對話。只能接續已儲存的歷史，執行中的工具與終端機狀態會留在主機。

`shared` 與 `memory login` 共用歷史，`mode host` 預設也共用。`memory separate` 預設看不到主機歷史。接續對話不必開啟 herdr、`sessions on` 或掛入整個家目錄。

## 與主機共用的內容

| 主機 | 容器 | 模式 |
| --- | --- | --- |
| `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh` | 家目錄下的相同路徑 | 可讀寫；不存在時會建立 |
| 工作區 | 相同的絕對路徑，以及 `~/work` | 可讀寫 |
| `~/.config/ccstatusline` | 家目錄下的相同路徑 | 可讀寫；存在時才掛入 |
| `SSH_AUTH_SOCK` 的 ssh-agent | 相同路徑 | 正在執行時才帶入 |
| Claude Code 的 session 名單與 socket | `~/.claude/sessions` 與 `$XDG_RUNTIME_DIR/cc-socks` | 可讀寫；執行 `just setup sessions on` 後才帶入 socket |
| herdr 與它的 socket | `/usr/local/bin/herdr`；socket 為相同路徑 | 唯讀；執行 `just setup herdr on` 後才帶入 |
| `~/.claude.json`、`~/.gitconfig` | 相同路徑 | 建立容器時複製 |

- agent 以絕對路徑查找記憶、信任設定與歷史，所以工作區保留主機的路徑。在 `~/work` 啟動的 CLI 會切換過去；rootless Docker 下，shell 也會。
- 在容器內更新的 token，主機也會同步更新。
- 容器內對 `~/.claude.json` 與 `~/.gitconfig` 的修改不會寫回主機。
- `gh` 與使用 HTTPS 的 Git 會使用主機的 GitHub 登入，所以 agent 能以你的權限 push 與開 PR。如果 `gh` 的 token 存在系統 keyring，容器無法讀取，`just run` 會在啟動容器時提示。要共用登入，請在主機執行 `gh auth login --insecure-storage`。之後 token 會以明文存在 `~/.config/gh/hosts.yml`。
- SSH 使用主機的 ssh-agent，所以 agent 可以使用其中所有的金鑰。金鑰檔案不會共用，除非你[掛入它們](#掛入更多目錄)；容器有自己的 `~/.ssh/known_hosts`。不想帶入時，以 `SSH_AUTH_SOCK= just run shell` 啟動容器。主機的 ssh-agent 重新啟動，或 `SSH_AUTH_SOCK` 改變（例如重新以 SSH 登入主機）時，請先執行 `just docker stop`。
- 第一次以 SSH 連線到某台伺服器時，會要求確認它的金鑰，所以沒有終端機時會失敗；請先在 `just run shell` 中連線一次。`user.signingkey` 是金鑰檔案的路徑時，Git 無法簽署；請改用 `key::<public key>`。
- 容器內的 Codex 不會自動啟動背景 daemon。不要在容器內執行 `codex agents`、`codex app-server daemon` 或 `codex remote-control`：它們會啟動 daemon，而 daemon 的狀態放在 `~/.codex`，會覆蓋主機 daemon 的狀態。請改用 `codex agents --no-daemon`，或在 Codex 中按 `←`。

## 掛入更多目錄

要讓 agent 使用主機的其他目錄，就指定它，例如 `just setup mount ~/.ssh`。要掛入整個家目錄，執行 `just setup home`。接著執行 `just docker stop`。兩者預設都不啟用。

- **掛入家目錄後，agent 可以讀取和修改你所有的金鑰、密碼與個人檔案**，也包含主機會執行的檔案，例如 `~/.bashrc`。
- 目錄保留相同的絕對路徑，可讀寫。要換路徑或設為唯讀，使用 `just setup mount DIR TARGET ro`；`TARGET` 是絕對路徑。唯讀可以避免誤寫，但不是安全界線：agent 可以在 privileged 容器中用 `sudo` 把掛載改成可寫。
- `just setup mount` 只列出額外掛載及已啟用的整個家目錄掛載。`just setup mount DIR off` 與 `just setup home off` 取消掛載，保留檔案。
- `DIR` 必須存在。同一目標的新掛載會取代舊掛載。目標不能是容器家目錄或其上層。巢狀掛載缺少掛載點時，啟動可能失敗。
- profile 使用 `just in NAME mount` 與 `just in NAME home`。新的 profile 一開始沿用 checkout 指定的目錄，但不沿用家目錄。

掛入家目錄時：

- `~/.claude.json`、`~/.gitconfig` 與 `~/.ssh` 是主機的檔案，不是副本，所以修改會寫回主機。工作區只在它的絕對路徑，不在 `~/work`。
- [分開記憶與登入](#分開記憶與登入)仍然有效：分開的目錄會蓋住主機的目錄。
- Bash 會依啟動方式讀取主機的 `~/.bashrc` 或 `~/.profile` 等設定檔。即使這些檔案把 `~/.local/bin` 排在最前面，直接啟動、執行整串指令或在 shell 中輸入的 `claude`、`codex` 與 `agy` 都使用 image 固定的版本。其他主機工具仍在搜尋路徑中。Bash 讀完設定後會還原容器的 `DOCKER_HOST`，讓 Docker 連到內層 daemon，主機模式則使用選定的主機 socket。
- 內層 Docker 不使用 `~/.docker`，因為其中的 context 與 credential helper 屬於主機；`DOCKER_CONFIG` 會指向別處。`GIT_CONFIG_*` 變數會加上 image 的 `gh`，因為 `~/.gitconfig` 中 `gh` 的路徑在容器內可能不存在。
- 容器偵測不到 Wi-Fi 名稱或 VPN，所以 `~/.ssh/config` 中檢查它們的 `Match exec` 規則不會生效。請在這些規則之前加上容器用的固定規則，以 `Match host NAME exec "test -e /.dockerenv"` 開頭。
- 需要 Docker Compose 2.24.4 以上。

### 保留內層 Docker 的映像與建置快取

預設移除容器時，內層 Docker 的資料也會消失。用 `just setup docker-data DIR` 選擇現有的本機目錄，再執行 `just docker stop`。下次執行 `just run shell` 時會把 `DIR/ai-agent-default` 掛到 `/var/lib/docker`。若使用 profile，請執行 `just in NAME docker-data DIR` 和 `just in NAME stop`，資料會放在 `DIR/ai-agent-profile-NAME`。

- 請用私人目錄，檔案系統須支援 `overlay2`，例如 ext4。請避免使用網路儲存。overlay 或 BuildKit 唯讀掛載失敗或其他實例持有鎖時會停止啟動。rootful 和 rootless Docker 請分開存放。容器設有 `DOCKER_HOST` 時會略過此掛載。
- **每個 checkout 請使用不同的 `DIR`。兩個 checkout 指定相同的 `DIR` 會共用 Docker 資料，在任一邊執行 `clean` 都會刪除兩邊的映像與 volume。**
- 用 `just setup docker-data` 查看選擇。`just setup docker-data off` 在下次停止後停用掛載並保留檔案。既有映像不會自動搬移。
- 若要**刪除內層 Docker 的所有資料**，包括 volume 和屬於 root 或 subuid 的檔案，請先停止容器，在停用設定或移除映像前執行 `just setup docker-data clean DIR` 或 `just in NAME docker-data clean DIR`。只會清空選定的子目錄，並保留識別檔。

## 分開記憶與登入

容器預設與主機共用記憶、設定與登入。要讓這個 checkout 與主機分開：

```bash
just setup memory separate
just docker stop
```

- 只有標準來源會自動切換。請檢查警告列出的目錄，這些目錄沿用自訂的 `[[volumes]]` 來源或 `just setup mount` 的額外掛載，可能仍共用登入與歷史。
- 之後 agent 使用 checkout 中 Git 忽略的 `data/memory/`。請從容器重新登入。
- 預設啟動容器時不會在主機家目錄建立 agent 與 GitHub CLI 的目錄。若啟用 `just setup sessions on`，啟動時仍會視需要建立 `~/.claude/sessions`。
- 用 `just setup home` 或 `just in NAME home` 掛載整個家目錄時，啟動容器會在主機補齊缺少的 agent 與 GitHub CLI 目錄，作為掛載點。
- 不會複製主機的記憶、設定或登入，包含 GitHub 的登入。agent 需要時，在 `just run shell` 中執行 `gh auth login`。狀態列使用預設設定。仍會帶入 ssh-agent。這不是沙箱：agent 仍可使用工作區的所有檔案。
- 執行 `just setup memory shared`，再執行 `just docker stop`，就會切回共用。兩個指令都不會刪除檔案。

要使用另一個帳號，但沿用主機的記憶、設定與歷史，請執行 `just setup memory login`，再執行 `just docker stop`。只有登入會分開。要指定 CLI 時，加上名稱：`just setup memory login codex`。

- 請從容器重新登入。登入存放在 `data/login/`；在容器登入或登出，不會改變主機的登入。這只是分開存放，並未隱藏：agent 仍可讀取主機的登入。
- 主機還沒有的設定、記憶與歷史，會建立在主機。其他新增的最上層檔案與目錄，會留在 `data/login/`；主機之後新增的，要執行 `just docker stop` 後才會出現。若同名，重啟後仍優先使用 `data/login/` 中的檔案或非空目錄。處理衝突前請先備份雙方資料。
- 其他登入仍使用主機的：`gh`，以及共用設定中的 token，例如 `~/.claude/settings.json` 的 `apiKeyHelper` 或 `env`。有這種 token 時，Claude Code 可能仍使用主機的帳號。
- `~/.claude.json` 只複製一次，不含帳號。之後任何一邊對它的變更，例如 `claude mcp add --scope user`，都不會傳到另一邊。
- 要封存 Codex 對話，請在 `just run shell` 中使用 `codex archive` 指令。在 Codex 畫面中封存只會失敗，對話不受影響。
- 主機的 `~/.codex/config.toml` 設定 `cli_auth_credentials_store = "keyring"` 時，無法從容器登入 Codex。請改成 `"auto"`：容器會使用檔案，主機仍使用 keyring。
- 使用另一個帳號執行 `claude -r` 時，會要求確認，並把對話複製成新的 session。之後請接續新的；接續舊的會再複製一次。這是 Claude Code 的行為。

## 多個工作區

用 `just in NAME` 選擇工作區。名稱限 1–31 個小寫英文字母、數字、`-` 或 `_`，以字母或數字開頭。請先建立目錄，解析後的路徑不得含空白或冒號。

```bash
mkdir -p ~/projects/abc_ws ~/projects/work_ws
just setup profile abc ~/projects/abc_ws
just setup profile work ~/projects/work_ws separate
just in abc claude
just in work shell
just in abc stop
just in work stop
```

- `just in NAME` 可以接 `claude`、`codex`、`agy`、`shell`、`stop`、`mount`、`home`、`herdr`、`sessions`、`mode`、`docker-data`。參數會傳給 CLI。
- 每個 profile 有自己的容器，全部使用這個 checkout 的 image，所以只要建置一次。
- `separate` 分開記憶與登入，`login` 只分開登入。省略模式時，新 profile 與主機共用，既有 profile 保留原模式。加上 `shared` 可改回共用。
- 設定在 `data/profile/NAME/setup.local.toml`，一開始是 `setup.local.toml` 的副本。可以直接編輯，執行 `just in NAME stop` 後生效。
- 要更換目錄或記憶的方式，就再執行一次 `just setup profile`。執行過 `just setup slug` 時，先執行 `just in NAME stop`，再執行 `just setup profile`。
- 要移除 profile，先停止它，再刪除 `data/profile/NAME/`。分開的登入與記憶也在裡面。
- herdr 與 session 訊息以 checkout 的開關為預設，profile 自己的設定優先。主機模式另有自己的開關。每個受影響的 profile 都要執行 `just in NAME stop`。

## herdr

執行 `just setup herdr on` 後，容器中的 agent 可以使用啟動它的 pane 的 `herdr`，herdr 也會把它們列為 agent。接著執行 `just docker stop`，再從 herdr 的 pane 啟動容器。個別 profile 可覆寫預設值，使用 `just in NAME herdr on` 或 `just in NAME herdr off`。`just setup herdr off` 可以關閉。 掛入整個家目錄會一併掛入 `~/.config/herdr` 下的預設 socket，只關閉 herdr 仍可連線，請一併執行 `just setup home off`。

> [!WARNING]
> 開啟後，agent 可以在主機上開啟 pane、對每個 pane 輸入並讀取其輸出。它們能以你的身分在主機上、容器之外執行任何指令。herdr 的 socket 所在目錄也會掛入；預設 session 的目錄包含 herdr 的設定與 log，以及所有具名 session 的 socket。

- 主機需有可執行的 herdr。`HERDR_SOCKET_PATH` 須指向專屬目錄內有效的 socket，例如 `$XDG_RUNTIME_DIR/herdr/herdr.sock`。容器會掛入整個目錄。
- herdr 會列出 `just run claude`、`just run codex`、`just run agy`，以及 `just in NAME` 啟動的 CLI，並顯示狀態：`working`；`blocked` 表示 agent 正在等待核准；`idle` 或 `done`。腳本可使用 `herdr agent list`、`herdr agent get` 或 `herdr agent wait`。
- 整串指令或 `just run shell -c` 若能辨識 CLI，herdr 會使用原生名稱。若未辨識出 CLI，之後在 shell 中啟動的 CLI 會使用下列自訂名稱。
- 在 `just run shell` 或 profile 的 shell 中，每個 pane 啟動一個 CLI。名稱為 `container-claude`、`container-codex` 或 `container-agy`。啟動時及每輪結束回報 `idle`，工作中回報 `working`，離開時釋放 pane。Claude Code 和 Codex 收到 `PermissionRequest` 時回報 `blocked`。agy 沒有等待核准的 hook，等待時仍可能顯示工作中。
- 從 shell 啟動時保留 `HERDR_*`，只在獨立掛載空間遮蔽已安裝的 herdr session 腳本，不改寫共用設定。若掛載失敗，CLI 會沿用原本的 hook，狀態可能停止更新。直接啟動維持原生辨識。若 `~/.gemini/config/hooks.json` 不存在或格式錯誤，agy 僅回報啟動與離開。已在執行的 agy server 可能沿用先前的 hook。
- herdr 開啟的 pane 是主機上的 shell。要從那裡啟動容器中的 agent，請在 checkout 中使用 `just run`。
- 容器若在 herdr 之外或從另一個 herdr session 啟動，`just run` 會提示，並在沒有 herdr 的情況下啟動 CLI。請執行 `just docker stop`，再從該 pane 啟動。herdr 更新後也要這樣做。
- herdr 重新啟動時，它的 Claude Code 與 Codex integration 會在主機上接續對話，而不是在容器中。若不要這樣，請在 herdr 設定檔的 `[session]` 下設定 `resume_agents_on_restore = false`。

## Session 之間的訊息

執行 `just setup sessions on`，再執行 `just docker stop` 後，容器中、此 checkout 的其他容器中與主機上的 Claude Code session 可以互相列出並傳送訊息，記憶分開時也可以。個別 profile 可覆寫預設值，使用 `just in NAME sessions on` 或 `just in NAME sessions off`。`just setup sessions off` 可以關閉。

> [!WARNING]
> 開啟後，容器中的 agent 可以傳訊息給你在主機上的 session，並得知它們的名稱與目錄。主機上的 session 可能依訊息行動，使用的是它自己的權限，而且在容器之外。

- 其他 checkout 的容器，也要在那裡開啟後才會加入。
- 容器使用主機的 `XDG_RUNTIME_DIR`。主機沒有設定時，socket 在 `/tmp/cc-socks`。

## 主機模式

執行 `just setup mode host`。若要分開全部三個 CLI 的登入，接著執行 `just setup memory login`。再執行 `just docker stop`，從容器重新登入選取的 CLI。`just setup mode container` 會還原先前的設定。

| | 原本的模式 | 主機模式 |
| --- | --- | --- |
| 登入 | 與主機共用 | 保留先前的 `memory login` 選擇（例如 `just setup memory login codex` 只分開 Codex），未選過才預設分開三者 |
| 網路與主機名稱 | 容器自己的 | 主機的 |
| Docker | 自己的 daemon，容器使用 privileged | 透過 socket 使用主機的；不使用 privileged |
| 檔案 | 工作區與 agent 目錄 | 整個家目錄與 `/tmp` |
| [herdr](#herdr)、[session 之間的訊息](#session-之間的訊息) | 關閉 | 開啟 |
| ssh-agent、`gh`、終端機顏色 | 主機的 | 主機的 |

> [!WARNING]
> 能使用主機的 Docker socket，就等於有主機的管理權限：agent 可以啟動一個能讀取和修改所有檔案的容器。rootless Docker 下，則只有你自己的權限。[整個家目錄](#掛入更多目錄)、[herdr](#herdr) 與 [session 之間的訊息](#session-之間的訊息)的風險也同樣存在；`/tmp` 中有其他程式的 socket，例如 `tmux`，agent 可以透過它們在主機上執行指令。

- 不共用網路時，執行 `just setup mode host no-network`。完全不使用 Docker 時，執行 `just setup mode host no-docker`。兩個字可以一起使用。其他項目則在之後使用 `just setup memory separate`、`just setup home off`、`just setup herdr off` 與 `just setup sessions off`。再執行一次 `just setup mode host`，只會改變網路與 Docker。
- 只有 `no-docker` 不是安全界線：agent 仍可透過 herdr、session 與家目錄中的檔案影響主機。主機與其他人共用時，還要執行 `just setup herdr off`、`just setup sessions off` 與 `just setup home off`。此時容器沒有 socket 與 privileged，也沒有主機的 `/tmp`。不能使用 `docker`；rootful Docker 下也不能使用 `sudo`；Codex 沙箱中的指令可能無法使用 `/proc`，例如 `ps`。
- 在工作區、家目錄與 `/tmp` 中，`docker run -v` 使用的路徑與主機相同。其他目錄以 `just setup mount` 加入。主機的家目錄不是 `/home/USER` 時，請改用工作區的絕對路徑。
- 容器執行主機的 `docker` 與它的 plugin，例如 `docker compose`。除非登入由 credential helper 保存，否則會使用 `~/.docker` 的登入。Docker 必須是本機的 socket，由 `DOCKER_HOST` 與目前的 context 決定。
- rootless Docker 早於 29.5，或設定了 `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS=false` 時，有自己的網路：`ip addr` 不同，也連不到主機 `127.0.0.1` 的服務。能夠判斷時，`just setup mode host` 會提示。
- 這個模式只用在 checkout 本身。profile 使用 `just in NAME mode host`。新的 profile 一開始是原本的模式。主機模式會取代 `[network] mode` 與 `[security] privileged`，並需要 Docker Compose 2.24.4 以上。

## 設定

`setup.toml` 是預設值。把你的修改放在 Git 忽略的 `setup.local.toml`，再執行 `just docker setup apply` 與 `just docker stop`。下一次 `just run` 就會使用新的設定。修改 `[[build.args]]` 時，還要在 `just docker stop` 之前執行 `just docker build`。要修改名稱，先執行 `just docker stop`，再執行 `just docker setup apply` 與 `just docker build`。`setup.local.toml` 中的清單會取代 `setup.toml` 的整份清單。

從 rc4 升級會保留已移除的掛載與自訂來源。只補新增的 `~/.config/gh`。共用記憶使用主機登入，獨立記憶使用 `data/memory/gh`。自訂記憶路徑時只提示加入指令。若要排除這項新掛載，刪除該項並在 `setup.local.toml` 加上 `# omit-mount /home/${USER_NAME}/.config/gh`。掛入整個家目錄仍可存取它。

| 設定 | 預設值 | 說明 |
| --- | --- | --- |
| `[[image.rules]]` | `ai_agent` | image 名稱 |
| `[project] name` | `""` | 留空時，Compose project 預設為 `<DOCKER_HUB_USER>-ai_agent` |
| `[[volumes]]` | 工作區與 agent 目錄 | 掛載；第一項是工作區，由 `just setup workspace` 寫入；agent 目錄由 `just setup memory` 寫入 |
| `[[build.args]]` | 台灣的鏡像站、`Asia/Taipei` | APT 鏡像站與時區 |
| `[network] mode` | `bridge` | rootless Docker 下，內層 Docker 需要這個設定 |
| `[security] privileged` | `true` | 內層 Docker 需要這個設定；rootless Docker 下，CLI 也需要 |

`just setup slug` 以 checkout 實際絕對路徑的雜湊前 12 碼將兩者命名為 `ai_agent-<hash>`。未執行 `just setup workspace` 時，名為 `docker_XXX` 的 checkout 優先用同層的 `XXX_ws`。否則從 checkout 本身往上找最近以 `_ws` 結尾的目錄，找不到就用 checkout。所有設定見 [`.base/README.md`](../.base/README.md)。

## Rootless Docker

在 rootless Docker 下，主機使用者在容器內是 uid 0，所以 image 的 uid 1000 不能使用主機的檔案。`as-host-user` 在 user namespace 中執行指令，把 uid 1000 對應到主機使用者，不是 root，也沒有 capability。CLI 與互動式 shell 會自動使用它；其他指令要自己加上：

```bash
just docker exec as-host-user python3 script.py
```

其中不能使用 `sudo`。需要 root 時，使用 `docker exec -it -u root <container> bash`。容器名稱是 `<project>-devel-1`，`<project>` 是 `.env.generated` 中的 `PROJECT_NAME`。

## 更新

先備份 `setup.local.toml` 與 `data/`。Git 版執行 `git pull`。壓縮檔版請解壓到別處，將版本目錄的**內容**（含隱藏檔）複製到原 checkout。新版移除的舊檔可能殘留。再依序執行 `just docker build`、`just docker stop`，每個 profile 另執行 `just in NAME stop`。

版本固定在 [`Dockerfile`](../Dockerfile)，CLI 不會自行更新。修改 npm 的版本，或依 [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json) 修改 `AGY_URL` 與 `AGY_SHA512`，再執行 `just docker build` 與 `just docker stop`。下一次 `just run` 就會啟動新版本。

## 清理

用 `pwd -P` 確認 checkout 路徑，查看 `.env.generated` 和各 `data/profile/NAME/.env.generated` 中的 `WS_PATH`。將專案移出 checkout，備份 `data/`（含登入與記憶），再停止所有容器。

```bash
just docker stop
for dir in data/profile/*; do [ ! -f "$dir/setup.local.toml" ] || just in "${dir##*/}" stop; done
```

若要刪除持久化的 Docker 資料，趁設定與 image 還在，對各自選用的目錄執行 `just setup docker-data clean DIR` 或 `just in NAME docker-data clean DIR`。最後移除 image。

```bash
docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
```

離開 checkout，手動刪除剛才確認的目錄，注意名稱中的版本號。

這些會留在主機上：含有共用登入與記憶的 `~/.claude`、`~/.codex`、`~/.gemini`、`~/.agents`、`~/.config/gh`，checkout 以外的專案，`just`，建置過的 `:test` image，以及 Docker 的建置快取與 `test-tools`、`config-gen` image；這個組織的其他 repo 也會使用它們。

## 開發與測試

建置 `test` image 時會執行測試。

```bash
just docker build test
```

[測試清單](test/TEST.md) · [使用者指令與 CI 覆蓋](test/COMMANDS.md) · [Changelog](changelog/CHANGELOG.md)

## 限制

- 不支援 GPU：GPU 版沒有移植（[#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)）。
- 只支援 x86_64，因為 `agy` 固定使用該平台的版本。
- 以 `encrypt_env.sh` 加密的 API key 不會傳給 CLI。請改用[登入](#登入)。

## 相關 repo

| Repo | 用途 |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | 組織內容器共用的腳本、測試與 CI |
