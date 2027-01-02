# 使用者指令與 CI 覆蓋

README 新增或修改指令時，在這裡加上對應的一列；`readme` job 會檢查 README 的每個指令都已列出。

| 指令 | 提供者 | 執行的 CI job | 說明 |
| --- | --- | --- | --- |
| `git clone https://github.com/ycpss91255-lab/ai_agent.git` | ai_agent | `readme` | 改為取得這次 CI 的 commit |
| `curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh \| bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"` | ai_agent | `readme` | 安裝到空的家目錄 |
| `just setup slug` | ai_agent | `readme` | |
| `just setup workspace ~/projects` | ai_agent | `readme` | 檢查容器寫入的檔案屬於主機使用者 |
| `just setup memory separate` | ai_agent | `readme`、`docker-build` | 檢查自訂來源與額外掛載的警告、容器仍使用自訂的 Codex 目錄、記憶在停止容器後仍保留，未掛載整個家目錄時，啟動前的 hook 不在主機家目錄新增項目，也能使用唯讀家目錄 |
| `just setup memory shared` | ai_agent | `readme`、`docker-build` | 檢查切回主機的檔案，並建立缺少的共用目錄 |
| `just setup memory login` | ai_agent | `readme`、`docker-build` | 檢查建立缺少的共用目錄、登入分開、設定寫回主機、主機的登入不變，且主機與容器可以接續彼此的對話 |
| `just setup memory login codex` | ai_agent | `docker-build` | 檢查只選擇指定的 CLI |
| `just setup mount ~/.ssh` | ai_agent | `readme` | 在主機的 `~/.ssh/config` 生效時檢查 |
| `just setup mount DIR TARGET ro` | ai_agent | `readme` | 檢查路徑與唯讀 |
| `just setup mount` | ai_agent | `readme` | 列出額外掛載及已啟用的整個家目錄掛載 |
| `just setup mount DIR off` | ai_agent | `readme` | 檢查不再掛入 |
| `just setup docker-data DIR` | ai_agent | `docker-build`、`readme` | 選擇內層 Docker 的資料目錄，檢查掛載與檔案系統 |
| `just setup docker-data` | ai_agent | `readme` | 顯示目前選擇 |
| `just setup docker-data off` | ai_agent | `docker-build`、`readme` | 停用後保留資料 |
| `just setup docker-data clean DIR` | ai_agent | `readme` | 停止後清空指定的專用子目錄 |
| `just in NAME docker-data DIR` | ai_agent | `docker-build` | 每個 profile 獨立選擇 |
| `just in NAME docker-data clean DIR` | ai_agent | 手動 | 只清理該 profile |
| `just setup home` | ai_agent | `readme`、`docker-build` | 檢查主機 `~/.bashrc` 與 `~/.profile` 不影響直接啟動、整串指令與 shell 的 CLI 版本及內層 Docker，並檢查獨立記憶的掛載點、`git`、`gh`、`ssh` 與分開的登入；主機的檔案內容、擁有者與權限不變 |
| `just setup home off` | ai_agent | `readme` | |
| `just in NAME mount` | ai_agent | `docker-build` | 單元測試 |
| `just in NAME home` | ai_agent | `docker-build` | 檢查獨立記憶的 profile 會補齊掛載點 |
| `just setup herdr on` | ai_agent | `readme`、`docker-build` | 測試僅 shell 啟用回報，直接啟動維持原生辨識。 CI 沒有 herdr；檢查 CLI 照常啟動並提示，實機以獨立的 herdr session 手動驗證 |
| `just setup herdr off` | ai_agent | `readme` | 檢查恢復原本的行為 |
| `just setup sessions on` | ai_agent | `readme` | 檢查共用 socket 目錄與容器的 pid 起點；訊息以假的 API 手動驗證 |
| `just setup sessions off` | ai_agent | `docker-build` | |
| `just setup mode host` | ai_agent | `readme` | 檢查主機的網路、Docker 與路徑，不使用 privileged，Codex 沙箱能啟動；主機的登入不變 |
| `just setup mode host no-network` | ai_agent | `docker-build` | 單元測試 |
| `just setup mode host no-docker` | ai_agent | `readme` | 檢查沒有 Docker，Codex 沙箱能啟動 |
| `just setup mode container` | ai_agent | `readme` | 檢查恢復原本的模式 |
| `just in NAME mode host` | ai_agent | `docker-build` | 單元測試 |
| `just in NAME herdr on` | ai_agent | `docker-build` | 單元測試 |
| `just in NAME herdr off` | ai_agent | `docker-build` | 單元測試 |
| `just in NAME sessions on` | ai_agent | `docker-build` | 單元測試 |
| `just in NAME sessions off` | ai_agent | `docker-build` | 單元測試 |
| `just run claude` | ai_agent | `readme` | 加上 `--version`；CI 沒有登入 |
| `just run codex` | ai_agent | `readme` | 加上 `--version`；CI 沒有登入 |
| `just run agy` | ai_agent | `readme` | 加上 `--version`；CI 沒有登入 |
| `just run claude auth login` | ai_agent | `readme` | 加上 `--help`，確認指令與參數存在；登入需要使用者授權 |
| `just run codex login --device-auth` | ai_agent | `readme` | 同上 |
| `just run agy login --no-browser` | ai_agent | `readme` | 同上 |
| `just run claude --version` | ai_agent | `readme` | |
| `just docker build` | base | `readme`、`release-archive` | |
| `just docker build test` | base | `docker-build` | build worker 直接建置同一個 target |
| `just docker setup apply` | base | `release-archive` | |
| `just run shell` | ai_agent | `readme`、`docker-build` | 用替身驗證 herdr 自訂名稱、狀態與離開釋放，驗證子程序保留 herdr 變數與 sudo 權限，agy 設定不存在時不建立檔案。另以 rc4 共用與分開記憶的設定檢查升級只補新 gh 掛載，移除的登入目錄保持隔離。容器停止時先啟動；在 shell 中切換到專案目錄並啟動 CLI。以本機假模型檢查三個 Claude Code、三個 Codex 分別在不同 worktree 提交 |
| `just run shell -c` | ai_agent | `docker-build` | Bats 檢查原生辨識與容器回報只啟用一種 |
| `just run "cd ~/projects/my-project && claude -r"` | ai_agent | `docker-build`、`readme` | Bats 檢查整串指令與 `just run shell -c` 的原生辨識和容器回報互斥、程序名稱、引號、TTY、退出碼與缺少掛載的提示。readme 以 `--version` 代替互動選單 |
| `claude --resume` | Claude Code | 手動 | 互動選單。readme 以假模型和指定的 session ID 檢查接續對話 |
| `codex resume` | Codex | 手動 | 互動選單。readme 以假模型和 codex exec resume 檢查接續對話 |
| `mkdir -p ~/projects/abc_ws ~/projects/work_ws` | coreutils | `readme` | 在建立 profile 前建立工作區 |
| `just setup profile abc ~/projects/abc_ws` | ai_agent | `readme` | 檢查使用自己的工作區與主機的登入 |
| `just setup profile work ~/projects/work_ws separate` | ai_agent | `readme` | 檢查不使用主機的登入 |
| `just in abc claude` | ai_agent | `readme` | 加上 `--version` |
| `just in work shell` | ai_agent | `readme` | 加上 `-c`，檢查工作區與檔案擁有者 |
| `just in abc stop` | ai_agent | `readme` | 檢查不影響預設的容器 |
| `just in work stop` | ai_agent | `readme` | |
| `just in NAME stop` | ai_agent | `readme` | 以上面的 `abc` 與 `work` 執行 |
| `just docker exec as-host-user python3 script.py` | ai_agent | `readme` | |
| `just docker stop` | base | `readme` | 清理時一併用 `just in NAME stop` 逐一停止 profile，確認移除 image 前沒有留下容器 |
| `docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"` | Docker | `readme` | 檢查 image 已移除 |
| `docker exec -it -u root <container> bash` | Docker | 無 | 只有手動驗證 |
| `docker run -v` | Docker | `readme` | 主機模式中，檢查工作區的路徑與主機相同 |
| `docker compose` | Docker | `readme` | 主機模式中，檢查使用主機的 plugin |
| `source script/local/one-directory.sh ..` | ai_agent | `readme` | 在專用 Bash 工作階段把主機寫入集中到上一層目錄 |
| `just check ..` | ai_agent | `readme` | 在啟動前與啟動後檢查，外部掛載與主機模式的 /tmp 都必須列出並拒絕 |
| `just check .. --watch DIR -- COMMAND` | ai_agent | `readme` | 監看範圍不得等於或位於允許目錄內 |
| `python3 script/local/check.py .. --watch DIR -- COMMAND` | ai_agent | `readme` | 比對指定範圍內、允許目錄外的檔案，涵蓋安裝至清理 |
| `pwd -P` | Bash | 手動 | 確認要刪除的 checkout 實際路徑 |
| `git pull` | Git | 手動 | 更新原有 checkout，保留設定與資料 |
