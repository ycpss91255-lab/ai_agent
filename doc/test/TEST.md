# TEST.md

**255 tests** owned by this repo. base ships its own smoke tests under `.base/` and runs them in the same build.

## test/bats/smoke/devel-test/agent_env.bats

### AI tools (14)

| Test | Description |
|------|-------------|
| `claude command is available` | Claude CLI installed |
| `agy command is available` | Antigravity CLI installed at the pinned version |
| `agy does not update itself` | The pinned version stays |
| `codex command is available` | Codex CLI installed |
| `codex does not start the daemon whose state is shared with the host` | `daemon_auto_start` is off with the user's other features set |
| `the user's codex settings win over the image's` | `~/.codex/config.toml` overrides `/etc/codex/config.toml` |
| `codex does not offer an update` | The pinned version stays |
| `gh is available at the pinned version` | GitHub CLI |
| `just is available at the pinned version` | The version base pins |
| `git uses gh's login for GitHub` | HTTPS only |
| `the directory above gh's login is writable` | Docker would create it as root |
| `the directories above common mounts are writable` | Docker would create them as root |
| `node is available` | Node.js runtime |
| `npm is available` | npm package manager |

### Dev tools (15)

| Test | Description |
|------|-------------|
| `git is available` | Version control |
| `python3 is available` | Python interpreter |
| `make is available` | Build tool |
| `cmake is available` | Build system generator |
| `g++ is available` | C++ compiler |
| `curl is available` | HTTP client |
| `wget is available` | HTTP client |
| `jq is available` | JSON processor |
| `rg (ripgrep) is available` | Fast search tool |
| `tree is available` | Directory listing |
| `bwrap is available` | Codex sandbox |
| `ssh is available` | Git and other hosts |
| `rsync is available` | File transfer |
| `ip is available` | Shows the network in host mode |
| `docker is available` | Container runtime |
| `gpg is available` | Encryption tool |

### System (8)

| Test | Description |
|------|-------------|
| `user is not root` | Non-root user |
| `user can sudo` | Sudo access |
| `timezone is Asia/Taipei` | Timezone setting |
| `LANG is en_US.UTF-8` | Locale setting |
| `work directory exists` | Work dir present |
| `work directory is writable` | Work dir permissions |
| `entrypoint.sh exists` | Entrypoint script present |
| `encrypt_env.sh is in PATH` | Encryption helper in PATH |

### Excluded tools (5)

| Test | Description |
|------|-------------|
| `tmux is NOT installed` | Agent containers exclude tmux |
| `vim is NOT installed` | Agent containers exclude vim |
| `fzf is NOT installed` | Agent containers exclude fzf |
| `terminator is NOT installed` | Agent containers exclude terminator |
| `gemini is NOT installed` | Replaced by agy |

## test/bats/smoke/shared/image_content.bats

Runs in both `devel-test` and `runtime-test`.

| Test | Description |
|------|-------------|
| `npm's download cache is not in the image` | Image size |

## test/bats/smoke/runtime-test/runtime_env.bats

| Test | Description |
|------|-------------|
| `the three CLIs run` | `claude`, `codex`, `agy` |
| `the agents' tools are installed` | Everything the scripts and agents call |
| `the build tools are not installed` | They stay in `devel` |
| `the CLIs start through as-host-user` | Each CLI on PATH is the wrapper |
| `an interactive shell has the host user drop-in` | bashrc drop-in |
| `user is not root and can sudo` | Non-root user |

## test/bats/smoke/devel-test/as_host_user.bats

| Test | Description |
|------|-------------|
| `as-host-user runs the command unchanged under rootful Docker` | No sudo, same uid |
| `as-host-user maps the user onto the host user under rootless Docker` | Enters a user namespace with the user's own uid |
| `as-host-user hands the home directory to the mapped user` | Home stays writable, bind mounts are skipped |
| `as-host-user does not enter the namespace twice` | Nested calls run directly |
| `as-host-user replaces a terminal type the container does not know` | Falls back to `xterm-256color` |
| `agent CLIs start through as-host-user` | Each CLI on PATH is the wrapper |
| `an interactive shell moves to the host user under rootless Docker` | `/etc/bash.bashrc` |
| `an interactive shell keeps its command, arguments and status under rootless Docker` | `bash -ic` |
| `a root shell stays root under rootless Docker` | `docker exec -u root` |
| `as-host-user runs the command unchanged for root` | No sudo |
| `an interactive shell keeps its script and arguments under rootless Docker` | `bash -i <script>` |
| `a login shell finds the agent CLI wrappers` | `/etc/profile` resets PATH |
| `an interactive shell stays as it is under rootful Docker` | `/etc/bash.bashrc` |
| `the entrypoint runs its command through as-host-user` | Entrypoint workload |
| `an interactive shell with the host's startup files still moves and starts the image's CLIs` | `~/.local/bin` of the host |
| `Bash keeps the image wrappers and inner Docker after host startup files` | Interactive, login and nested Bash, including host tools on PATH |
| `Bash preserves the selected host Docker socket and image CLIs` | Host mode with a conflicting socket in both startup files |
| `as-host-user leaves the owner of mounted directories alone` | `/proc/self/mountinfo` |
| `rootless ownership and seeding exclude other starts but the CLI holds no lock` | A competing start cannot remove a temporary file during the ownership scan or snapshot copy. The CLI can take the lock and inherits no descriptor. |

## test/bats/smoke/devel-test/herdr.bats

| Test | Description |
|------|-------------|
| `Claude and Codex report shell turns and release even on failure` | Replay prompt, approval, tool and stop events with a failing herdr stub. Check session suppression, output, arguments and exit status. |
| `agy merges private hooks without claiming approval detection` | Simulate the mount and replay invocation and stop. Preserve the shared file. |
| `direct launches and shells without herdr do not self-report` | No global Codex hooks or extra reports. |
| `missing agy settings stay absent and only startup and exit are reported` | No new directory, file or mount. |
| `only the installed session script is masked for each CLI` | Preserve the original file, child environment, sudo and CLI arguments. |
| `unavailable namespaces leave the CLI usable without injecting hooks` | Warn and start the unmodified CLI. |

In an isolated herdr session, compare `herdr pane current --current`, `sudo -n id` and `NoNewPrivs` before and inside the CLI. Compare names and hashes of fixture settings after exit. With the rootless single-UID mapping, sudo already lacks a mapped UID 0. The wrapper cannot restore it.

The image uses [Claude Code hooks](https://code.claude.com/docs/en/hooks) and [Codex hooks](https://developers.openai.com/codex/hooks/) for `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Stop` and `Interrupt`. Claude Code also handles `PostToolUseFailure` and `StopFailure`. [agy hooks](https://antigravity.google/docs/hooks/?tab=cli) include `SessionStart`, `PreInvocation`, `PostInvocation`, `PreToolUse`, `PostToolUse` and `Stop`. Use `PreInvocation` and `Stop` because a model invocation can end before the turn does. A tool call alone does not imply approval. The wrapper owns startup and exit for all three, even without a session end event.

## test/bats/smoke/devel-test/host_login.bats

| Test | Description |
|------|-------------|
| `the host's directories are mounted at their own path over a directory with the login` | Paths that the CLIs record stay valid on the host |
| `nothing but the logins is left out` | Organization settings and MCP logins too |
| `every Codex database is the host's, whatever its name` | `CODEX_SQLITE_HOME` |
| `settings, memory and history the host does not have yet are created there` | New host |
| `a symbolic link of the host stays the same link` | Skills, dotfiles |
| `starting again follows the host and keeps the container's files` | Nothing is overwritten |
| `an entry that both sides have is reported and not hidden` | Message with the directory |
| `the host's claude.json is copied once and without its account` | No mixed accounts, race, bad JSON |
| `messages between sessions use the host's session list even if the login has one` | `just setup sessions on` |
| `codex archive runs where a rename between the host's directories works` | `with-host-codex` |
| `codex archive sees the host's directory without its login` | `bwrap`, which AppArmor allows |

## test/bats/smoke/devel-test/runc_rootless.bats

| Test | Description |
|------|-------------|
| `runc-rootless raises a score below its own` | `oomScoreAdj` in the bundle |
| `runc-rootless keeps a score above its own` | `oomScoreAdj` in the bundle |
| `runc-rootless keeps 64-bit integers intact` | Unlimited rlimits |
| `runc-rootless passes other calls to runc` | No bundle, no change |
| `the inner dockerd uses runc-rootless under rootless Docker` | Entrypoint |
| `the inner dockerd keeps its default runtime under rootful Docker` | Entrypoint |
| `pid files left by a previous start are removed before dockerd starts` | `docker restart`; dockerd and its containerd |
| `the pid file of a running dockerd is kept` | |
| `docker-data refuses a ready daemon using the wrong driver` | Simulated vfs daemon |

## test/bats/smoke/devel-test/container_start.bats

| Test | Description |
|------|-------------|
| `every container starts its pids at a place of its own` | Claude Code names its session list entries after them |
| `the host's pids are left alone when the container shares them` | `pid: host` |
| `a container that cannot choose its pids uses some up instead` | Not privileged |
| `the container is ready without sudo` | `no-docker` under rootful Docker |
| `the container is ready once its pids are spread` | The first CLI waits for it |
| `the user owns the runtime directory Docker made for the sockets` | `just` writes to it |
| `a runtime directory of the host or of somebody else stays as it is` | Mounted, or not as Docker makes it |

## test/bats/smoke/devel-test/host_mode.bats

| Test | Description |
|------|-------------|
| `just setup mode host shares everything but the logins, and can be undone` | One command |
| `just setup mode host says so when a rootless Docker has a network of its own` | Before 29.5; silent if unknown |
| `just setup mode container restores the earlier settings` | `login codex`, home, herdr; twice |
| `just setup mode container leaves no settings behind in a checkout without its own` | No `[[volumes]]` |
| `just setup mode container restores the user's own mounts and env_90` | Keeps a workspace changed since |
| `changing the options keeps what was turned off` | `no-network`, `no-docker` |
| `a failing just setup mode host changes nothing` | Old Compose, `setup.sh` fails |
| `just setup mode refuses what it does not know` | Nothing is saved |
| `host mode uses the host's network and Docker without privileges` | `compose.host.yaml` |
| `host mode without Docker gets no socket and no writable /proc/sys` | Shared hosts |
| `host mode stops when the Docker is not a local socket` | TCP, missing socket |
| `host mode uses the host's Docker login unless a helper program keeps it` | `DOCKER_CONFIG` |
| `the original mode sets no network, privileges or Docker` | Unchanged |
| `a container without sudo gets a runtime directory of its own` | `no-docker` under rootful Docker |
| `host mode of the checkout changes nothing for its profiles` | `compose.host.yaml` |
| `a profile can turn off what the checkout turned on` | herdr and sessions |
| `a profile has its own mode and herdr setting` | `just in NAME mode`, `herdr`, `sessions` |
| `messages between sessions turned on in a profile are for that profile only` | Other containers unchanged |
| `herdr turned on in a profile is mounted in that profile only` | Other containers unchanged |
| `the container uses the Docker that DOCKER_HOST names instead of its own` | No inner `dockerd`, no wait |
| `just docker run refuses a checkout in host mode` | It would ignore the mode |

## test/bats/smoke/devel-test/host_settings.bats

| Test | Description |
|------|-------------|
| `a command started in ~/work moves to the workspace's host path` | Agents find the host's memory |
| `a command started outside ~/work stays where it is` | No other directory changes |
| `the host's claude.json is copied in with mode 0600` | First start |
| `the host's gitconfig is copied in and an existing one is kept` | First and later starts |
| `the copied gitconfig uses the image's gh` | The host's `gh` may be elsewhere |
| `an existing claude.json in the container is kept` | Later starts |
| `the pre-run hook creates the shared directories and the snapshot` | Host side |
| `the pre-run hook succeeds when the host has no claude.json` | Host side |
| `the pre-run hook drops a snapshot the host no longer has` | Host side |
| `the pre-run hook leaves an empty host home empty with separate memory` | No new entries |
| `the pre-run hook accepts a read-only host home for a separate profile` | Uses the profile's settings |
| `the pre-run hook creates mount points for separate memory with the home mounted` | Checkout mount points without a settings snapshot |
| `the pre-run hook creates mount points for a separate profile with its home mounted` | Profile-specific home setting |
| `the pre-run hook creates the shared directories with separate logins` | Memory stays shared |
| `the pre-run hook keeps no snapshot when the memory is separate` | Host side |
| `the host's claude.json is copied in under rootless Docker` | First start |
| `nothing in a mounted home is copied, chowned or taken for the workspace` | Rootful and rootless |
| `a command in ~/work still moves when the workspace is the home` | Agents find the host's memory |
| `a late first start cannot overwrite another CLI's settings` | Concurrent creation of Claude and Git settings |

## test/bats/smoke/devel-test/host_mounts.bats

| Test | Description |
|------|-------------|
| `nothing is mounted for what the host does not have` | Nothing is created on the host |
| `the host's ssh-agent is mounted at the same path` | `SSH_AUTH_SOCK` |
| `the host's ccstatusline settings are mounted unless the memory is separate` | Status line |
| `a profile gets its own list of mounts` | Separate profile |
| `the chosen directories are mounted, read-only if asked` | `just setup mount` |
| `a chosen directory that is gone stops the start and is not created` | Host side |
| `the whole home is mounted under the agent directories and without ~/work` | `just setup home` |
| `git finds the image's gh when the home is mounted` | The host's `gh` may be elsewhere |
| `nothing is created in the home for a mount inside it` | Docker would create it |
| `herdr is mounted read-only in a herdr pane once the user turned it on` | Off by default |
| `a socket directory of somebody else is not mounted` | Claude Code could not use it |
| `herdr is not mounted when its socket is directly in a directory others use` | Home, its parents, `/tmp`, runtime directory |
| `Claude Code's session list and sockets are mounted once the user turned it on` | Off by default |
| `Claude Code's sockets are in /tmp when the host has no runtime directory` | Same place as on the host |
| `the container starts without Claude Code's sockets when they cannot be shared` | The CLI still starts |
| `nothing is created in a mounted directory for a mount inside it` | Default and chosen mounts |
| `a symlink in a mounted directory is followed as in the container` | Relative, absolute, dangling and looping |
| `the command that removes a mount is quoted` | Paths with spaces |
| `a mount that is refused comes with the commands that help` | `mkdir`, and `off` only for chosen mounts |
| `a separate login works with the home, and a chosen directory wins inside it` | Nested mounts are not refused |
| `herdr is mounted read-only in a herdr pane once the user turned it on` | Off by default |
| `a socket directory of somebody else is not mounted` | Claude Code could not use it |
| `herdr is not mounted when its socket is directly in a directory others use` | Home, its parents, `/tmp`, runtime directory |
| `Claude Code's session list and sockets are mounted once the user turned it on` | Off by default |
| `Claude Code's sockets are in /tmp when the host has no runtime directory` | Same place as on the host |
| `the container starts without Claude Code's sockets when they cannot be shared` | The CLI still starts |
| `docker-data mounts a dedicated directory and off keeps it` | Bind mount with no automatic directory creation |
| `docker-data refuses an unrelated directory or a lost marker` | Protect existing files |
| `docker-data distinguishes the container Docker host from the outer socket` | Rootless host and external daemon |
| `docker-data rejects a network filesystem before starting Docker` | Simulated NFS |
| `an empty Docker host keeps the Docker data mount` | Empty Compose string |
| `an external Docker host explains the skipped mount on stderr` | One line on stderr |
| `clean rejects an unselected parent and a symlink before calling Docker` | No cleanup container starts |
| `one directory explains a workspace hidden by the private home` | Suggest disabling the home mount |

## test/bats/smoke/devel-test/gh_login.bats

| Test | Description |
|------|-------------|
| `a gh login in the keyring gives a hint on stderr only` | The container cannot read the keyring |
| `a gh login in the file gives no hint` | Current and older format |
| `only the active gh account counts` | Several accounts |
| `an expiring gh login in the file gives no hint` | `refreshable_oauth_token` |
| `the gh hint names only the hosts whose login is in the keyring` | GitHub Enterprise |
| `there is no gh hint without gh, without a login or with separate memory` | Nothing to share |

## test/bats/smoke/devel-test/upgrade.bats

### Earlier release candidates (12)

The fixtures come from rc4 slug and workspace setup, with and without separate memory. Only the slug and workspace path are normalized. The README check also starts containers from both lists.

| Test | Description |
| --- | --- |
| `rc4 shared gains the host gh mount` | Report the added target and how to exclude it |
| `rc4 separate gains private gh storage without importing a host login` | Create storage under the checkout |
| `upgrade preserves custom sources and extra mounts without restoring removed defaults` | Preserve the omitted snapshot |
| `an explicit omission keeps a default mount out` | Respect a target marked with omit-mount |
| `a custom mount under memory does not change shared mode during startup` | Ignore unrelated sources |
| `unlisted targets stay absent during upgrades` | Require explicit enrollment |
| `rc4 omissions of Claude and Codex survive startup and workspace setup` | Keep login mounts absent |
| `equivalent gh targets in settings and extra mounts prevent duplicates` | Normalize paths |
| `custom memory never imports host gh on upgrade` | Print guidance only |
| `absolute host sources and targets switch to private memory` | Match expanded paths |
| `separate warns for each custom source and keeps it` | Name both skipped targets, switch standard sources and stay quiet in shared and login modes |
| `separate warns only for extra mounts over profile memory` | Report exact and nested targets, ignoring unrelated and checkout mounts |

## test/bats/smoke/devel-test/just_profile.bats

| Test | Description |
|------|-------------|
| `just setup profile gives a workspace its own settings and shares the image` | One checkout, several workspaces |
| `just setup profile separate keeps the logins inside the profile` | Accounts are kept apart |
| `just setup profile login keeps only the logins inside the profile` | Second account |
| `just docker run refuses a separate login it cannot mount` | The host's login is not used by accident |
| `just setup profile again keeps the user's settings and logins` | Edits and logins stay |
| `just setup profile refuses bad input and leaves nothing behind` | Name, directory and mode |
| `just in starts the profile's own container and passes arguments and exit code` | Usable in scripts |
| `just in never copies the host's settings into a separate profile` | `~/.claude.json` and `~/.gitconfig` |
| `just in enters the running container of the profile` | Host variables do not change the target |
| `just in applies edited settings before it starts the container` | Only when the settings changed |
| `just run uses the checkout's own compose project` | Host variables do not change the target |
| `just in refuses to start without the profile's workspace` | No empty or wrong directory |
| `just in generates the settings again after the checkout moved` | Separate logins stay visible |
| `just in chooses the mounts of the profile, which start as a copy without the home` | `just in NAME mount` and `home` |
| `just setup profile asks to stop a container whose name would change` | No container is left behind |
| `just in does not generate the settings again when nothing is newer` | Same time stamp |
| `just in asks for a build when the image is missing` | Image is shared |
| `just in stop removes only the profile's container` | Others keep running |
| `just in names the profiles that exist and the commands it knows` | Help for a wrong name |
| `just in asks for a build when the container does not become ready` | Names the profile's stop command |
| `profiles keep separate Docker data under the same parent` | Independent opt-in and storage |

## test/bats/smoke/devel-test/just_recipes.bats

| Test | Description |
|------|-------------|
| `just run executes one command line with container Bash and returns its status` | Container home, quoting, non-TTY, exit code and missing mount hint |
| `just run keeps terminal options and the original CLI and shell arguments` | TTY and argument boundaries |
| `herdr sees the first CLI command and ignores arguments and quoted text` | Host process name with herdr enabled and disabled |
| `herdr uses exactly one reporting path for command strings and shell -c` | Native detection for recognized CLIs, shell reporting otherwise |
| `just run starts the container first when it is not running` | Arguments are passed on |
| `just run asks for a build when the container does not become ready` | The image is older; the CLI starts after 5 seconds |
| `just run gives the gh hint when it starts the container and not when it enters` | A failing check does not stop the start |
| `just run asks for a build when the image is missing` | Docker's own errors stay |
| `just run asks for a build in a checkout that was never set up` | No `.env.generated` |
| `just run enters the running container when its image is gone` | No build needed |
| `just run enters the running container` | No second container |
| `just run passes the host's terminal type and colours on` | Only with a terminal |
| `just run passes the host's ssh-agent on` | Same name and path |
| `just run passes the pane's herdr variables on once the user turned it on` | Different for every pane |
| `just run says how to get herdr into a container started without it` | The CLI still starts |
| `just run refuses to share a directory that holds more than herdr` | The CLI still starts |
| `herdr sees the CLI's name instead of docker` | Listed as an agent |
| `just run refuses to start without the chosen workspace` | No empty directory |
| `just run applies edited settings before it starts the container` | Like a profile |
| `just run writes compose.yaml again when it is missing` | Only `.env.generated` is left |
| `just run returns the CLI's exit code and keeps stdout clean` | Usable in scripts |
| `two just run at the same time start the container once` | No race |
| `just setup slug gives each checkout its own image and project name` | Two checkouts |
| `just setup workspace points the first mount at the directory and keeps the others` | Relative path |
| `just setup workspace leaves the settings alone when the directory is missing` | |
| `just setup workspace rejects a path base cannot mount` | Spaces and colons |
| `just setup memory separate keeps logins and memory in the checkout` | Other mounts stay |
| `just setup memory shared goes back to the host's logins and memory` | Nothing is deleted |
| `just setup memory login separates only the chosen logins` | Memory stays shared |
| `just setup memory refuses a CLI it does not know` | Nothing changes |
| `just setup memory leaves the user's own env_90 alone` | Both directions |
| `just setup memory changes nothing when it cannot separate everything` | Missing mount, wrong argument |
| `just setup sessions turns messages between sessions on and off` | Wrong argument changes nothing |
| `just setup herdr turns herdr on and off` | Wrong argument changes nothing |
| `just run waits for docker-data and reports startup failure without starting the CLI` | Timeout, logs and teardown |

## test/bats/smoke/devel-test/just_mount.bats

| Test | Description |
|------|-------------|
| `just setup mount keeps the path by default and can be repeated, listed and undone` | Nothing else changes |
| `just setup mount keeps the path of a symlink` | `~/.ssh` may be one |
| `just setup mount refuses what it cannot mount` | Nothing is saved |
| `just setup home is off until it is chosen and can be undone` | States the risk |
| `just setup home needs a Compose that can replace the list of mounts` | `!override` |

## script/ci/docker_data_check.sh

The `readme` job runs this script after building the image, then repeats it with `unsupported`. Inside the disposable container a tmpfs-backed OverlayFS covers the data directory. The nested overlay mount must fail, the error must identify the mount failure and the container must be removed. It checks that cleanup preserves files under an unselected parent, with missing or invalid markers, behind symlinks, on other filesystems and in locked or unmounted directories. Run `bash script/ci/docker_data_check.sh DIR` manually in an idle, freshly built checkout. Choose a local directory that supports overlay2. It checks the mount and driver, a refused cleanup while in use, the image and BuildKit cache after recreation, ownership after cleanup, and exit on the stop signal. On storage known to reject overlay2 or BuildKit read-only mounts, use `bash script/ci/docker_data_check.sh DIR unsupported` to check that startup fails.

## test/bats/smoke/devel-test/one_directory.bats

| Test | Description |
|------|-------------|
| `one directory redirects the installer, Docker, buildx and temporary files` | Overrides inherited paths |
| `one directory refuses a symlink before creating anything through it` | No writes through the link |
| `check lists all outside settings including symlink destinations and sibling prefixes` | Nonzero exit |
| `watch rejects the allowed directory and its descendants before running a command` | No empty comparison |
| `watch reports added and changed files but ignores the allowed tree` | Deliberate writes to a sibling |
| `watch returns the command status when nothing escaped` | Command failure stays visible |
| `one directory refuses an outside checkout before installation` | No setup files created |
| `one directory overrides inherited temporary directories` | Includes just's temporary directory |

## script/ci/one_directory_check.sh

The README job compares a temporary host home's metadata before installation and after image and checkout removal. The allowed subtree is excluded. It runs the pinned installer, setup with separate memory, build, all three CLIs with `--version`, and stop. It changes the workspace and checks that an unrelated broken profile cannot block startup and a selected stale profile refreshes automatically. It checks planned and active mounts and adds an outside mount targeting `/var/lib/docker` to verify rejection before it can be used. It verifies that both the check and startup reject host mode’s external `/tmp` mount. The comparison cannot see transient files removed between snapshots or writes beyond the watched directory.

## script/ci/release_archive_check.sh

Runs in the `release-archive` CI job, before any release. It packs the release archives as the release worker does, unpacks the `tar.gz` and the `zip`, and runs `just docker setup apply` and `just docker build` in each.

## script/ci/readme_check.sh

With docker-data selected, host mode with and without Docker must omit the data mount.

Runs in the `readme` CI job. It checks that the four READMEs have the same commands and structure, that their links and anchors exist, and that [COMMANDS.md](COMMANDS.md) lists every command. It fails if a test file here has the name of one of base's, which it would replace in the image. Then it runs the README's commands in an empty home directory, from the clone to `just docker stop`. `just run <CLI>` gets `--version`, because CI has no login. It also checks that files made in the shared directories belong to the host user, that the errors of failing commands are shown and `just run` adds none of its own, that Codex does not start its daemon by itself, that the inner Docker runs a container, that `just setup memory` switches between the host's files and GitHub login and separate ones, that `just setup mount` and `just setup home` make the host's files usable without changing any of them, that the container's `just` has the pinned version, that a CLI starts in a project directory, that a custom Codex source triggers a warning and remains mounted, that cleanup stops the default container and a running profile before removing the image and leaves the checkout intact, and that `just run` asks for a build once the image is gone. With a whole home mounted, both Bash startup files prepend fake host CLIs and export a missing Docker socket. CI checks direct CLI launches, a command string, login Bash and commands typed into interactive Bash. The login commands get `--help`.

## script/ci/release_notes_check.sh

Runs in the `readme` CI job. It checks that the release notes hold only the section of the released version, that a version without a section is refused, and that the changelog's links exist.

## Concurrent CLIs

Keep the main repository and its linked worktrees under the mounted workspace so Git can follow both directions of the links. Use a separate branch per agent. The worktrees share Git objects, refs and repository configuration. `just setup memory separate` separates the checkout from the host. It still gives all three processes the same home.

The `readme` job runs [three_clis.sh](../../script/ci/three_clis.sh) in a disposable test home. [fake_model.mjs](../../script/ci/fake_model.mjs) serves Claude's `/v1/messages` and Codex's `/v1/responses` on loopback. Each tool call writes a different value to the same relative path, stages it and commits. A pre-commit hook waits for all three branches of the group before releasing any of them. CI checks the CLI results, each branch's diff and file contents, and clean worktrees. The fixture grants Bash and unrestricted Codex command execution for its temporary repositories. Run it only in a disposable test environment.

### Monitoring from another machine

- For interactive panes, enable [herdr](../../README.md#herdr) and start the CLI directly via `just run`. Query `herdr agent list`, then `herdr agent get` or `herdr agent wait` by pane. For `just run shell`, check the custom agent label, then check that the entry disappears when the CLI exits. agy cannot signal approval waits. Treat `blocked` as a request for attention and `unknown` as inconclusive. An idle pane alone does not prove that a commit succeeded.
- For SSH jobs, use one connection per worktree, for example `just run shell -c 'cd tree-a && exec claude -p --output-format json "task"'`. Capture stdout and stderr separately. Wait for the remote exit status and check the JSON result for `is_error: false`. With `codex exec --json`, read JSON lines through `turn.completed` and check the exit status. Check the resulting commit in both cases. A disconnected client may leave a process running.
- `agy login --status` checks authentication only. With no account, `agy -p` can wait for browser authorization. Bound the wait inside the container.

### Lab procedure and limits

Run the short check in a scratch checkout with an empty home and a disposable workspace. Copy `script/ci/fake_model.mjs` into that workspace and run `just run shell -s -- fake_model.mjs <script/ci/three_clis.sh`. The model polls unfinished Codex commands via `write_stdin`. A final model reply can otherwise precede completion of a long command.

For the manual run, repeat with shared and separate memory. Use a fresh set of worktrees per group. In the mixed group, run `agy -p` in the third worktree with a 30-second timeout. For sustained overlap, have each pre-commit hook append a timestamp once a second for 182 seconds. Sample `ps -eo pid,ppid,comm,rss,pcpu,stat` every two seconds. For the interruption check, kill one Claude process after both Claude processes and Codex enter the hooks. Verify the other two commits. In a fresh run stop the container during the hooks, check the container exit status with `docker wait` and verify removal.

This workload tests concurrent tool execution and waiting. It does not measure model inference or establish a capacity limit. Fake credentials cannot verify OAuth refresh or provider account limits. The lab had no herdr session. Rootless ran inside a test container without systemd resource limits. The rootful simulation reproduces file ownership with a user namespace still in effect.

### Observations for #138

With Claude Code 2.1.355, Codex 0.179.0 and agy 1.6.2, the counts below are successful CLI runs with verified commits. Each row used one container at a time. The stop column reports the container exit code after the fix.

| Docker | Memory | Three Claude | Three Codex | One of each | Survivors after SIGKILL | Stop |
| --- | --- | --- | --- | --- | --- | --- |
| Rootful (simulated) | shared | 3/3 | 3/3 | 2/3 | 2/2 | 143, removed |
| Rootful (simulated) | separate | 3/3 | 3/3 | 2/3 | 2/2 | 143, removed |
| Rootless (nested) | shared | 3/3 | 3/3 | 2/3 | 2/2 | 143, removed |
| Rootless (nested) | separate | 3/3 | 3/3 | 2/3 | 2/2 | 143, removed |

- All three processes overlapped in the mixed group. Claude and Codex committed. `agy` requested Google authorization and timed out (124). Its help offered no model endpoint override. No agy tool calls or commits were verified.
- The fake Codex API key remained configured. Its file and both CLIs' settings retained their checksums. Claude reported a login with the supplied fake API key. JSON, TOML and session JSONL parsed, and Codex SQLite integrity checks passed. These checks cannot detect every lost update. On a fresh home concurrent Codex starts logged a system skills installation error (`Directory not empty`) even though all three tasks succeeded. Verify required skills before dispatch.
- The killed Claude exited with 137. Its already running Git child still completed the commit in every run. Check the branch before retrying. Originally the background shell ignored SIGTERM and Docker sent SIGKILL after ten seconds. With the new background command the container exited on SIGTERM (143). The attached job still exited with 137, so finish work before stopping.
- Inside the container, a separate clone of base at `0ead654` passed `script/test/check_test_md_drift.sh` and 19 tests in `just_version_spec.bats` and `adr_numbering_spec.bats` using the inner Docker.

Two groups ran the long hook. Each yielded 92 samples with all three CLI processes alive. Other groups used short hooks. RSS sums can count shared pages twice. CPU sums are the three processes' lifetime averages from `ps` (100% = one core). The process count includes all container processes, including the sampler and concurrent checks.

| Group | Combined RSS (MiB) | Highest sampled CPU | Last sampled CPU | Container processes |
| --- | --- | --- | --- | --- |
| Three Claude, simulated rootful, shared | 441–452 | 86.9% | 1.2% | 18–31 |
| Three Codex, nested rootless, separate | 454–474 | 100.9% | 0.6% | 15–27 |
