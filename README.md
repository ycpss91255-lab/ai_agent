# ai_agent

[![CI](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml/badge.svg)](https://github.com/ycpss91255-lab/ai_agent/actions/workflows/main.yaml)

![Language](https://img.shields.io/badge/Language-Bash-blue?style=flat-square)
![Testing](https://img.shields.io/badge/Testing-Bats-orange?style=flat-square)
![ShellCheck](https://img.shields.io/badge/ShellCheck-Compliant-brightgreen?style=flat-square)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue?style=flat-square)](LICENSE)

**[English](README.md)** | **[繁體中文](doc/README.zh-TW.md)** | **[简体中文](doc/README.zh-CN.md)** | **[日本語](doc/README.ja.md)**

Run Claude Code, OpenAI Codex and Antigravity CLI (`agy`) in one container that shares the host's memory, settings and logins.

> [!WARNING]
> This is not a sandbox. An agent in the container can read and write your workspace and the host's agent settings and hooks, which the host then runs, and can use your GitHub login. The container is privileged because it runs its own Docker daemon; in [host mode](#host-mode) it does neither, but can use the host's Docker.

## Table of contents

- [Quick start](#quick-start)
- [One private directory](#one-private-directory)
- [Log in](#log-in)
- [Daily use](#daily-use)
- [Resume a host conversation](#resume-a-host-conversation)
- [What is shared with the host](#what-is-shared-with-the-host)
- [Mount more directories](#mount-more-directories)
- [Separate memory and logins](#separate-memory-and-logins)
- [Several workspaces](#several-workspaces)
- [herdr](#herdr)
- [Messages between sessions](#messages-between-sessions)
- [Host mode](#host-mode)
- [Configuration](#configuration)
- [Rootless Docker](#rootless-docker)
- [Update](#update)
- [Clean up](#clean-up)
- [Development and tests](#development-and-tests)
- [Limitations](#limitations)
- [Related repositories](#related-repositories)

## Quick start

**Prerequisites**

- A Linux x86_64 host, or WSL 2.
- Docker Engine with Compose v2, rootful or rootless. Your account needs access to it.
- `git`, `curl`, `bash`, GNU coreutils and `flock` (util-linux).
- An account for each CLI you want to use. See [Log in](#log-in).

Clone the repository. Run all remaining commands from the checkout root.

```bash
git clone https://github.com/ycpss91255-lab/ai_agent.git
cd ai_agent
```

Install the project's pinned version of [`just`](https://just.systems). Add the `export` line to your shell startup file. If `~/.local/bin/just` exists, the installer stops with `already exists`; add `--force` after `bash -s --` to replace it.

```bash
curl --proto '=https' --tlsv1.2 -sSf https://just.systems/install.sh | bash -s -- --to "$HOME/.local/bin" --tag "$(./.base/dist/script/base/just-version.sh)"
export PATH="$HOME/.local/bin:$PATH"
```

Set up this checkout once, then build the image. `just setup slug` gives the checkout its own image and container names. `just setup workspace` chooses the directory that holds your projects; the path must exist and contain no spaces or colons.

```bash
just setup slug
just setup workspace ~/projects
just docker build
```

Start an agent, or open a shell in the container. The first command also starts the container.

```bash
just run claude
just run codex
just run agy
just run shell
```

## One private directory

On a shared host with local rootful Docker, use a fresh private directory for this checkout and its files. Use Bash and `python3`. Clone directly inside that directory. From the checkout, **before installing** `just`, run `source script/local/one-directory.sh ..` in a dedicated shell. Repeat in each new shell. Skip the startup file edit. This changes `HOME`, disables history saving, and disconnects ssh-agent and herdr for this shell. Exit the shell to return to normal.

Follow the installation and setup above. Create `~/projects` first. After choosing the workspace, run `just setup memory separate` and `just check ..` before building. Stop on any failure. Keep every workspace and extra mount inside the directory.

Host writes relative to the private directory

- Installer — `home/.local/bin/just`
- Docker CLI and buildx — `home/.docker/`, `home/.docker/buildx/`
- Temporary files and runtime sockets — `tmp/`, `run/`
- Home, XDG settings, cache and state — `home/`
- Checkout, generated settings, logs and separate memory — `ai_agent/`, `ai_agent/data/memory/`
- Projects — `home/projects/`

**Exception** — the Docker daemon controls images, layers, volumes, build cache and container logs. Its reported data root is informational. This project cannot relocate that storage. If your policy covers it, ask the administrator to verify the daemon before use.

`just check ..` lists settings, planned bind sources and active binds for the checkout and profiles, including read-only mounts. It follows symlinks and exits nonzero for external paths or an incomplete check. In this mode `just run` checks before entry. This privileged container provides no security boundary. Use trusted files and avoid concurrent changes. Startup checks only the selected configuration. If the workspace is under the container home, mounting the private home hides it. Use `just setup home off`.

In this shell, `just setup mode host` requests the host Docker socket and `/tmp`. The check lists external paths and blocks startup. Use `just setup mode container` to restore the previous settings. Host mode skips `docker-data` even with `no-docker`.

For a before/after comparison use `just check .. --watch DIR -- COMMAND` with the directory to observe and the command to run. Changes outside the allowed tree are printed and fail the check. CI watches a disposable home from installation through cleanup. Snapshots miss short-lived files and changes beyond the watched tree, and include other processes’ changes. Hard links and nested filesystems need separate review. Choose a watch directory outside the allowed tree. In this check CI runs each CLI only with `--version`.

## Log in

If you are logged in to a CLI on the host, the container uses the same login. Otherwise log in on the host, or from the container. Each command prints a URL; open it in any browser and follow the instructions.

```bash
just run claude auth login
just run codex login --device-auth
just run agy login --no-browser
```

The login is saved outside the container, so it remains after `just docker stop`:

| CLI | Saved in |
| --- | --- |
| Claude Code | `~/.claude/.credentials.json` |
| Codex | `~/.codex/auth.json` |
| `agy` | `~/.gemini/antigravity-cli/` |

With [separate memory](#separate-memory-and-logins), the same files are in `data/memory/` of the checkout.

## Daily use

Arguments go to the CLI, and its exit code comes back. The agents start in the workspace directory. Open as many terminals as you like; they share one container, which keeps running until you stop it. After the host or Docker restarts, `just run` creates the container again.

```bash
just run claude --version
just run shell
just docker stop
```

These are the commands you need:

| Command | Result |
| --- | --- |
| `just run claude`, `just run codex`, `just run agy` | Start a CLI, and the container if it is not running |
| `just run shell` | Open a shell in the container, and start the container if it is not running |
| `just docker stop` | Stop and remove the container; files outside the shared directories are lost |
| `just docker build` | Build the image again after an update; a running container keeps the old one until `just docker stop` |

- Everything else is optional: [separate memory](#separate-memory-and-logins), [several workspaces](#several-workspaces), [host mode](#host-mode) and [configuration](#configuration).
- Run a whole Bash command in the container with `just run "cd ~/projects/my-project && claude -r"`. Use outer single quotes to keep the host shell from expanding variables and command substitutions. If the directory is missing, check the path, then use `just setup mount DIR` and `just docker stop` if needed.
- With herdr enabled, the host process takes the name of the first recognizable command among `claude`, `codex` and `agy`, even if Bash later skips it. If none is recognized, herdr treats it like `just run shell`.
- Use one terminal or SSH connection per agent. Keep the main repository and all three Git worktrees in the workspace. In each shell, change to a different worktree on its own branch. Even with separate memory, the three processes share settings and logins. [Tests and limits](doc/test/TEST.md#concurrent-clis) cover three Claude Code or three Codex sessions. We could only test `agy` up to login.
- Exit a CLI or shell before you close its terminal. Otherwise it keeps running in the container until `just docker stop`.
- In a [herdr](https://herdr.dev) pane, use the same `just run` commands. To let the agents use herdr too, see [herdr](#herdr).

## Resume a host conversation

Finish work and exit the host CLI. Run `just run shell`, then `cd my-project` to return to the same absolute path. Run `claude --resume` or `codex resume` and select the conversation. Only saved history carries over. Running tools and terminal state stay on the host.

`shared` and `memory login` share history, as does `mode host` by default. With `memory separate`, host history is normally unavailable. You need neither herdr nor `sessions on` nor a whole-home mount.

## What is shared with the host

| Host | Container | Mode |
| --- | --- | --- |
| `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents`, `~/.config/gh` | Same path under the home directory | Read-write; created if missing |
| The workspace | The same absolute path, and `~/work` | Read-write |
| `~/.config/ccstatusline` | Same path under the home directory | Read-write; only if it exists |
| The ssh-agent in `SSH_AUTH_SOCK` | Same path | Only if it is running |
| Claude Code's session list and sockets | `~/.claude/sessions` and `$XDG_RUNTIME_DIR/cc-socks` | Read-write; the sockets only after `just setup sessions on` |
| herdr and its socket | `/usr/local/bin/herdr`; the socket at the same path | Read-only; only after `just setup herdr on` |
| `~/.claude.json`, `~/.gitconfig` | Same path | Copied when the container is created |

- The agents look up memory, trust and history by absolute path, so the workspace keeps its host path. A CLI started in `~/work` moves there; under rootless Docker, shells do too.
- A token refreshed in the container is refreshed for the host.
- Changes to `~/.claude.json` and `~/.gitconfig` in the container do not reach the host.
- `gh`, and Git over HTTPS, use the host's GitHub login, so the agents can push and open pull requests with your permissions. If `gh` keeps its token in the system keyring, the container cannot read it, and `just run` says so when it starts the container. Run `gh auth login --insecure-storage` on the host to share the login. The token is then stored in plain text in `~/.config/gh/hosts.yml`.
- SSH uses the host's ssh-agent, so the agents can use every key in it. Key files are not shared unless you [mount them](#mount-more-directories), and the container has its own `~/.ssh/known_hosts`. To keep the ssh-agent out, start the container with `SSH_AUTH_SOCK= just run shell`. If the host's ssh-agent was restarted or `SSH_AUTH_SOCK` changed, for example after you logged in to the host again over SSH, run `just docker stop` first.
- The first SSH connection to a server asks to accept its key, so it fails without a terminal; make it once in `just run shell`. Git cannot sign if `user.signingkey` is the path of a key file; use `key::<public key>` instead.
- Codex does not start its background daemon by itself in the container. Do not run `codex agents`, `codex app-server daemon` or `codex remote-control` there: they start one, and its state is in `~/.codex`, so it would overwrite that of the host's daemon. Use `codex agents --no-daemon`, or press `←` in Codex, instead.

## Mount more directories

To give the agents another directory of the host, name it, for example `just setup mount ~/.ssh`. To give them your whole home directory, run `just setup home`. Then run `just docker stop`. Both are off by default.

- **With the home directory, the agents can read and change all your keys, passwords and personal files**, and files the host runs, such as `~/.bashrc`.
- A directory keeps its absolute path and is read-write. For another path, or read-only, use `just setup mount DIR TARGET ro`; `TARGET` is an absolute path. Read-only prevents mistakes, but it is not a security boundary: an agent can use `sudo` in the privileged container to make the mount writable.
- `just setup mount` lists only extra mounts and the whole home if enabled. Remove them with `just setup mount DIR off` and `just setup home off`. Files stay in place.
- `DIR` must exist. A new mount replaces one at the same target. The container home and its ancestors are reserved. Startup may reject nested mounts with missing mount points.
- For a profile, use `just in NAME mount` and `just in NAME home`. A new profile starts with the directories of the checkout, but without the home directory.

With the home directory:

- `~/.claude.json`, `~/.gitconfig` and `~/.ssh` are the host's files, not copies, so changes reach the host. The workspace is only at its absolute path, not at `~/work`.
- [Separate memory and logins](#separate-memory-and-logins) still work: their directories cover the host's.
- Bash reads the host's startup files, including `~/.bashrc` or `~/.profile` when applicable. Even if they put `~/.local/bin` first, direct launches, whole commands and shell sessions use the image's pinned `claude`, `codex` and `agy`. Other host tools remain on the search path. Bash restores the container's `DOCKER_HOST` after startup so Docker uses its inner daemon or the selected host socket in host mode.
- The inner Docker does not use `~/.docker`, whose contexts and credential helpers belong to the host: `DOCKER_CONFIG` points elsewhere. `GIT_CONFIG_*` variables add the image's `gh`, because the path of `gh` in `~/.gitconfig` may not exist in the container.
- The container cannot see the Wi-Fi name or the VPN, so `Match exec` rules in `~/.ssh/config` that check them do not apply. Add a fixed rule for the container before them, which starts with `Match host NAME exec "test -e /.dockerenv"`.
- It needs Docker Compose 2.24.4 or newer.

### Keep inner Docker images and build cache

By default the inner Docker loses its data when the container is removed. To keep it, choose an existing local directory with `just setup docker-data DIR`, then run `just docker stop`. The next `just run shell` mounts `DIR/ai-agent-default` at `/var/lib/docker`. For a profile use `just in NAME docker-data DIR` and `just in NAME stop`. Its directory is `DIR/ai-agent-profile-NAME`.

- Use a private directory on a filesystem that supports `overlay2`, such as ext4. Avoid network storage. Startup fails if the overlay or read-only BuildKit mount fails or another instance holds the lock. Use separate directories for rootful and rootless Docker. If the container has `DOCKER_HOST`, it skips this mount.
- **Use a different `DIR` for each checkout. Two checkouts that select the same `DIR` share Docker data. Running `clean` in either checkout deletes the images and volumes of both.**
- `just setup docker-data` shows the selection. `just setup docker-data off` disables it after the next stop and keeps the files. Existing images are never migrated.
- To **delete all inner Docker data**, including volumes and files owned by root or subordinate UIDs, stop the container and run `just setup docker-data clean DIR` or `just in NAME docker-data clean DIR` before disabling the setting or removing the image. This empties only the selected subdirectory and keeps its marker.

## Separate memory and logins

By default the container shares memory, settings and logins with the host. To keep them apart for this checkout:

```bash
just setup memory separate
just docker stop
```

- Only standard sources switch automatically. Check warnings for directories still using custom `[[volumes]]` sources or extra mounts from `just setup mount`. They may still share logins and history.
- The agents then use `data/memory/` in the checkout, which Git ignores. Log in again from the container.
- By default, starting the container leaves the host's agent and GitHub CLI directories untouched. If you enable `just setup sessions on`, startup still creates `~/.claude/sessions` if needed.
- When you mount the whole home directory with `just setup home` or `just in NAME home`, startup creates any missing agent and GitHub CLI directories on the host as mount points.
- Nothing of the host's memory, settings or logins is copied, including GitHub's. Run `gh auth login` in `just run shell` if the agents need it. The status line uses its defaults. The ssh-agent is still passed on. This is not a sandbox: the agents can still use every file in the workspace.
- `just setup memory shared`, then `just docker stop`, goes back. Neither command deletes any files.

To use another account with the host's memory, settings and history, run `just setup memory login`, then `just docker stop`. Only the logins are separate. To choose the CLIs, name them: `just setup memory login codex`.

- Log in again from the container. Its logins are in `data/login/`; logging in or out there does not change the host's. They are only kept apart, not hidden: the agents can still read the host's logins.
- Settings, memory and history that the host does not have yet are created there. Other new top-level files and directories stay in `data/login/`; those that the host gets later appear after `just docker stop`. After a restart, files and nonempty directories in `data/login/` still take precedence over later host entries of the same name. Back up both before resolving conflicts.
- Other logins are still the host's: `gh`, and any token in the shared settings, such as `apiKeyHelper` or `env` in `~/.claude/settings.json`. With such a token, Claude Code may still use the host's account.
- `~/.claude.json` is copied only once, without its account. Later changes to it on either side, such as those of `claude mcp add --scope user`, do not reach the other.
- Archive Codex conversations with the `codex archive` command in `just run shell`. Archiving in the Codex screen only fails; the conversation stays as it is.
- If `~/.codex/config.toml` on the host has `cli_auth_credentials_store = "keyring"`, Codex cannot log in from the container. Change it to `"auto"`: the container then uses a file, and the host its keyring.
- With another account, `claude -r` asks for confirmation and copies the conversation to a new session. Continue with the new one; the old one would be copied again. This is how Claude Code works.

## Several workspaces

Use `just in NAME` for each workspace. Names are 1–31 lowercase ASCII letters, digits, `-` or `_`, starting with a letter or digit. Create the directories first. Resolved paths cannot contain whitespace or colons.

```bash
mkdir -p ~/projects/abc_ws ~/projects/work_ws
just setup profile abc ~/projects/abc_ws
just setup profile work ~/projects/work_ws separate
just in abc claude
just in work shell
just in abc stop
just in work stop
```

- `just in NAME` takes `claude`, `codex`, `agy`, `shell`, `stop`, `mount`, `home`, `herdr`, `sessions`, `mode`, `docker-data`. Arguments go to the CLI.
- Every profile has its own container. All use the image of this checkout, so build it once.
- Use `separate` for separate memory and logins or `login` for separate logins only. Omitting the mode shares with the host for a new profile and keeps the current mode for an existing one. Use `shared` to switch back.
- The settings are in `data/profile/NAME/setup.local.toml`, which starts as a copy of `setup.local.toml`. You can edit it; the changes apply after `just in NAME stop`.
- Run `just setup profile` again to change the directory or the memory. After `just setup slug`, run `just in NAME stop` first, then `just setup profile`.
- To remove a profile, stop it, then delete `data/profile/NAME/`. Separate logins and memory are in there.
- For herdr and session messages, checkout switches supply defaults. A profile’s own settings take priority. Host mode uses its own switches. Run `just in NAME stop` for each affected profile.

## herdr

With `just setup herdr on`, the agents in the container can use the `herdr` of the pane they were started in, and herdr lists them as agents. Then run `just docker stop`, and start the container from a herdr pane. For a profile, override the default with `just in NAME herdr on` or `just in NAME herdr off`. `just setup herdr off` turns it off. Mounting the whole home also exposes the default socket in `~/.config/herdr`. To disconnect it, also run `just setup home off`.

> [!WARNING]
> The agents can then open panes on the host, type into every pane and read its output. They can run any command on the host as you, outside the container. The directory of herdr's socket is mounted too; for the default session it holds herdr's settings and logs, and the sockets of all named sessions.

- Use an executable herdr on the host. `HERDR_SOCKET_PATH` must point to a live socket in a dedicated directory, such as `$XDG_RUNTIME_DIR/herdr/herdr.sock`. The container mounts the entire directory.
- herdr lists `just run claude`, `just run codex` and `just run agy`, and `just in NAME` with a CLI, with their state: `working`, `blocked` when the agent waits for approval, `idle` or `done`. Use `herdr agent list`, `herdr agent get` or `herdr agent wait` in scripts.
- For a quoted command or `just run shell -c`, herdr uses the native CLI name when recognized. Otherwise a CLI started later in the shell uses the custom names below.
- Inside `just run shell` or a profile shell, run one CLI per pane. It appears as `container-claude`, `container-codex` or `container-agy`. It reports `idle` at startup and after a turn, `working` during a turn and releases the pane on exit. Claude Code and Codex report `blocked` on `PermissionRequest`. agy has no approval hook and can still show as working while waiting.
- Shell launches preserve `HERDR_*` and mask the installed herdr session script in a private mount namespace. Shared settings stay unchanged. If the mount fails, the CLI starts with its original hooks and status updates may stop. Direct launches keep native detection. agy only reports startup and exit when `~/.gemini/config/hooks.json` is missing or invalid. A running agy server may still use its earlier hooks.
- A pane that herdr opens is a shell on the host. To start an agent in the container from there, use `just run` in the checkout.
- If the container was started outside herdr, or from another herdr session, `just run` says so and starts the CLI without herdr. Run `just docker stop`, then start it from the pane. Do the same after an update of herdr.
- When herdr restarts, its Claude Code and Codex integrations resume the conversation on the host, not in the container. To prevent this, set `resume_agents_on_restore = false` under `[session]` in the configuration of herdr.

## Messages between sessions

With `just setup sessions on`, then `just docker stop`, Claude Code sessions in the container, in other containers of this checkout and on the host can list each other and send messages, also with separate memory. For a profile, override the default with `just in NAME sessions on` or `just in NAME sessions off`. `just setup sessions off` turns it off.

> [!WARNING]
> The agents in the container can then send messages to your sessions on the host, and learn their names and directories. A session on the host may act on such a message with its own permissions, outside the container.

- Containers of another checkout take part once it is turned on there too.
- The container uses the host's `XDG_RUNTIME_DIR`. If the host has none, the sockets are in `/tmp/cc-socks`.

## Host mode

Run `just setup mode host`. To separate all three CLI logins, run `just setup memory login` next. Then run `just docker stop` and log in again for the selected CLIs. `just setup mode container` restores the previous settings.

| | Original mode | Host mode |
| --- | --- | --- |
| Logins | Shared with the host | Keeps the previous `memory login` selection (e.g. `just setup memory login codex` separates only Codex). Otherwise separates all three |
| Network and host name | Its own | The host's |
| Docker | Its own daemon, in a privileged container | The host's, through its socket; not privileged |
| Files | The workspace and the agent directories | The whole home directory and `/tmp` |
| [herdr](#herdr), [messages between sessions](#messages-between-sessions) | Off | On |
| ssh-agent, `gh`, terminal colours | The host's | The host's |

> [!WARNING]
> Whoever can use the host's Docker socket has administrator rights on the host: an agent can start a container that reads and changes every file. Under rootless Docker, it has only your own rights. The risks of [the whole home directory](#mount-more-directories), [herdr](#herdr) and [messages between sessions](#messages-between-sessions) apply too, and `/tmp` holds sockets of other programs, such as `tmux`, through which an agent can run commands on the host.

- To keep the network apart, run `just setup mode host no-network`. To use no Docker at all, run `just setup mode host no-docker`. The two words can be combined. For the rest, use `just setup memory separate`, `just setup home off`, `just setup herdr off` and `just setup sessions off` afterwards. Running `just setup mode host` again changes only the network and Docker.
- `no-docker` alone is not a security boundary: an agent can still act on the host through herdr, the sessions and the files in your home directory. On a host that you share with others, also run `just setup herdr off`, `just setup sessions off` and `just setup home off`. The container then has neither the socket nor privileges, nor `/tmp` of the host. `docker` does not work in it, nor `sudo` under rootful Docker, and commands in the Codex sandbox may not be able to use `/proc`, for example `ps`.
- `docker run -v` takes the same paths as on the host for the workspace, the home directory and `/tmp`. Add other directories with `just setup mount`. If your home directory on the host is not `/home/USER`, use absolute paths of the workspace instead.
- The container runs the host's `docker` and its plugins, such as `docker compose`. It uses the logins in `~/.docker`, unless a credential helper keeps them. Docker has to be a local socket; `DOCKER_HOST` and the current context select it.
- Rootless Docker before 29.5, or with `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS=false`, has a network of its own: `ip addr` differs, and services on the host's `127.0.0.1` are out of reach. `just setup mode host` says so when it can tell.
- The mode applies only to the checkout itself. For a profile, use `just in NAME mode host`. A new profile starts in the original mode. Host mode overrides `[network] mode` and `[security] privileged`, and needs Docker Compose 2.24.4 or newer.

## Configuration

`setup.toml` holds the defaults. Put your changes in `setup.local.toml`, which Git ignores, then run `just docker setup apply` and `just docker stop`. The next `just run` uses them. Changes to `[[build.args]]` also need `just docker build` before `just docker stop`. To change the names, run `just docker stop` first, then `just docker setup apply` and `just docker build`. A list in `setup.local.toml` replaces the whole list in `setup.toml`.

Upgrading from rc4 preserves removed mounts and custom sources. Only `~/.config/gh` is new. Shared memory uses the host login and separate memory uses `data/memory/gh`. With custom memory paths, setup prints a command instead of adding a mount. To omit this new mount, remove its entry and add `# omit-mount /home/${USER_NAME}/.config/gh` to `setup.local.toml`. Mounting the entire home still exposes it.

| Setting | Default | Description |
| --- | --- | --- |
| `[[image.rules]]` | `ai_agent` | Image name |
| `[project] name` | `""` | An empty project name gives `<DOCKER_HUB_USER>-ai_agent` by default |
| `[[volumes]]` | Workspace and agent directories | Mounts; the first is the workspace, written by `just setup workspace`; the agent directories by `just setup memory` |
| `[[build.args]]` | Taiwan mirrors, `Asia/Taipei` | APT mirrors and time zone |
| `[network] mode` | `bridge` | The inner Docker needs it under rootless Docker |
| `[security] privileged` | `true` | The inner Docker needs it; under rootless Docker, the CLIs too |

`just setup slug` sets both names to `ai_agent-<hash>` using the first 12 hex digits of a hash of the physical checkout path. Without `just setup workspace`, a `docker_XXX` checkout first looks for a sibling `XXX_ws`. Otherwise the search starts at the checkout and goes up to the nearest directory ending in `_ws`, falling back to the checkout. All settings are in [`.base/README.md`](.base/README.md).

## Rootless Docker

Under rootless Docker the host user is uid 0 in the container, so the image's uid 1000 cannot use the host's files. `as-host-user` runs a command in a user namespace that maps uid 1000 onto the host user, without root or capabilities. The CLIs and interactive shells use it automatically. Add it to any other command:

```bash
just docker exec as-host-user python3 script.py
```

`sudo` does not work inside it. For root, use `docker exec -it -u root <container> bash`. The container is `<project>-devel-1`, where `<project>` is `PROJECT_NAME` in `.env.generated`.

## Update

Back up `setup.local.toml` and `data/` first. For Git, run `git pull`. For an archive, extract elsewhere and copy the **contents** of the versioned directory, including hidden files, into the existing checkout. Files removed upstream may remain. Then run `just docker build`, `just docker stop` and `just in NAME stop` for each profile.

The versions are pinned in the [`Dockerfile`](Dockerfile) and the CLIs do not update themselves. Edit the npm versions, or `AGY_URL` and `AGY_SHA512` from the [`agy` manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json), then run `just docker build` and `just docker stop`. The next `just run` starts the new versions.

## Clean up

Check the checkout path with `pwd -P` and `WS_PATH` in `.env.generated` and each `data/profile/NAME/.env.generated`. Move projects out of the checkout and back up `data/` (including logins and memory). Stop all containers.

```bash
just docker stop
for dir in data/profile/*; do [ ! -f "$dir/setup.local.toml" ] || just in "${dir##*/}" stop; done
```

To delete persistent Docker data, use `just setup docker-data clean DIR` or `just in NAME docker-data clean DIR` for each selected directory while the settings and image still exist. Then remove the image.

```bash
docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
```

Leave the checkout and manually delete only the exact directory you verified, including any version suffix.

These stay on the host: `~/.claude`, `~/.codex`, `~/.gemini`, `~/.agents`, `~/.config/gh` with shared logins and memory, projects outside the checkout, `just`, the `:test` image if you built it, and Docker's build cache with the `test-tools` and `config-gen` images, which other repositories of this organization also use.

## Development and tests

The tests run while the `test` image is built.

```bash
just docker build test
```

[Test list](doc/test/TEST.md) · [User commands and CI coverage](doc/test/COMMANDS.md) · [Changelog](doc/changelog/CHANGELOG.md)

## Limitations

- No GPU support: the GPU variant was not ported ([#74](https://github.com/ycpss91255-lab/ai_agent/issues/74)).
- x86_64 only, because `agy` is pinned to that build.
- API keys encrypted with `encrypt_env.sh` do not reach the CLIs. [Log in](#log-in) instead.

## Related repositories

| Repository | Role |
| --- | --- |
| [base](https://github.com/ycpss91255-lab/base) | Shared scripts, tests and CI for the organization's containers |
