#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
repo="${PWD}"
readmes=(README.md doc/README.zh-TW.md doc/README.zh-CN.md doc/README.ja.md)
fail() { printf 'readme_check: %s\n' "$*" >&2; exit 1; }

blocks() { awk '/^```bash$/ { inside = 1; next } /^```$/ { if (inside) print "--"; inside = 0; next } inside' "$1"; }
shape() { sed -nE 's/^(#+|\||- ).*/\1/p' "$1"; }
inline() { awk '/^```/ { inside = !inside; next } !inside' "$1" | grep -oE '`[^`]+`' | sort; }

for readme in "${readmes[@]}"; do
  diff <(blocks README.md) <(blocks "${readme}") || fail "${readme}: commands differ from README.md"
  diff <(shape README.md) <(shape "${readme}") || fail "${readme}: sections, lists or tables differ from README.md"
  diff <(inline README.md) <(inline "${readme}") || fail "${readme}: inline code differs from README.md"
  while read -r link; do
    [[ -e "$(dirname "${readme}")/${link%%#*}" ]] || fail "${readme}: broken link ${link}"
  done < <(grep -oE '\]\([^)#][^)]*\)' "${readme}" | sed -E 's/^\]\((.*)\)$/\1/' | grep -v '^https\?:')
  while read -r anchor; do
    grep -Fxq -- "${anchor}" <<<"$(sed -nE 's/^#+ //p' "${readme}" | tr 'A-Z ' 'a-z-')" || fail "${readme}: broken anchor #${anchor}"
  done < <(grep -oE '\]\(#[^)]*\)' "${readme}" | sed -E 's/^\]\(#(.*)\)$/\1/')
done

while read -r command; do
  grep -Fq "| \`${command//|/\\|}\` |" doc/test/COMMANDS.md || fail "doc/test/COMMANDS.md does not list: ${command}"
done < <(blocks README.md | grep -E '^(just|docker|git|curl) ')
while read -r command; do
  grep -Eq "^\| \`${command}[ \`]" doc/test/COMMANDS.md || fail "doc/test/COMMANDS.md does not list: ${command}"
done < <(grep -oE '`(just|docker) [^`]+`' README.md | tr -d '`')

same="$(find test/bats/smoke .base/dist/test/bats/smoke -name '*.ba*' -printf '%f\n' | sort | uniq -d)"
[[ -z "${same}" ]] || fail "test/bats/smoke: these files replace base's tests of the same name: ${same}"

mapfile -d '' -t block < <(blocks README.md | awk 'BEGIN { RS = "--\n"; ORS = "\0" } { print }')
[[ "${#block[@]}" == 12 ]] || fail "README.md: expected 12 bash blocks, found ${#block[@]}"

export DOCKER_CONFIG="${DOCKER_CONFIG:-${HOME}/.docker}"
HOME="$(mktemp -d)"
export HOME
cleanup() {
  if [[ -n "${server:-}" ]]; then kill "${server}" 2>/dev/null || true; fi
  if [[ -z "${cleaned:-}" && -f "${HOME}/ai_agent/.env.generated" ]]; then
    (
      cd "${HOME}/ai_agent"
      for conf in data/profile/*/setup.local.toml; do
        [[ ! -e "${conf}" ]] || just in "$(basename "$(dirname "${conf}")")" stop
      done
      just docker stop
      image="$(sed -n 's/^IMAGE_NAME=//p' .env.generated)"
      [[ "${image}" != ai_agent-* ]] || docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/${image}:devel"
    ) || true
  fi
  rm -rf -- "${HOME:?}"
}
trap cleanup EXIT
git config --global url."${repo}".insteadOf https://github.com/ycpss91255-lab/ai_agent.git
git config --global --add safe.directory "${repo}/.git"
mkdir -p "${HOME}/projects/my-project"
echo 'print("script.py ran")' >"${HOME}/projects/script.py"

run_block() {
  printf '== block %s\n' "$1"
  local line
  while IFS= read -r line <&3; do
    printf '$ %s\n' "${line}"
    case "${line}" in
      'just run '*' login'*) line+=" --help" ;;
      'just run shell') line="{ sleep 5; echo 'cd my-project && claude --version && as-host-user pwd >where; exit'; sleep 10; } | timeout 60 script -qec '${line}' /dev/null" ;;
      'just run '*' '*) ;;
      'just in '*' shell') line+=" -c 'pwd; ls -A \"\${HOME}/.codex\"; touch made'" ;;
      'just in '*' claude') line+=" --version" ;;
      'just run '*) line+=" --version" ;;
    esac
    eval "${line}" </dev/null 3<&-
  done 3< <(printf '%s' "${block[$1]}")
}

(
  mkdir "${HOME}/allowed" "${HOME}/outside"
  cd "${HOME}/allowed"
  run_block 0
  python3 script/local/check.py "${HOME}/allowed" --watch "${HOME}" -- bash script/ci/one_directory_check.sh "${block[1]}"
)

cd "${HOME}"
run_block 0
run_block 1
[[ "$(command -v just)" == "${HOME}/.local/bin/just" ]] || fail "just was not installed from the README"
run_block 2
if (( $# )); then
  bash "$1" "${2:-${HOME}}"
  (
    fixture="${HOME}/projects/unsupported-storage.sh"
    cp .env.local "${HOME}/saved.env"
    trap 'mv "${HOME}/saved.env" .env.local; rm -f -- "${fixture}"' EXIT
    cat >"${fixture}" <<'EOF'
if [[ "$0" == /usr/local/bin/docker-data && "${1:-}" == start ]]; then
  set -e
  sudo mount -t tmpfs tmpfs /mnt
  sudo mkdir /mnt/upper /mnt/work
  sudo mount -t overlay overlay -o lowerdir=/var/lib/docker,upperdir=/mnt/upper,workdir=/mnt/work /var/lib/docker
fi
EOF
    printf '\nBASH_ENV=%s\n' "${fixture}" >>.env.local
    bash "$1" "${2:-${HOME}}" unsupported
  )
fi
rc4_settings() {
  local slug
  slug="$(sed -n 's/^IMAGE_NAME=//p' .env.generated)"
  sed "s|ai_agent-000000000000|${slug}|g; s|/projects|${HOME}/projects|" "test/bats/smoke/devel-test/rc4/$1.toml" >setup.local.toml
}
rc4_settings shared
sed -i "16,23d" setup.local.toml
mkdir -p "${HOME}/.codex" "${HOME}/.claude"
echo fake >"${HOME}/.codex/auth.json"
echo fake >"${HOME}/.claude/.credentials.json"
just run shell -c 'test ! -e "$HOME/.codex/auth.json" && test ! -e "$HOME/.claude/.credentials.json"' || fail "upgrade restored omitted logins"
just docker stop
rm "${HOME}/.codex/auth.json" "${HOME}/.claude/.credentials.json"
rc4_settings shared
run_block 3
grep -Fq '"${HOME}/.config/gh"' setup.local.toml || fail "just run did not upgrade rc4 shared memory"
run_block 4 2>&1 | tee "${HOME}/login.log"
grep -Fq 'Usage: claude auth login' "${HOME}/login.log" || fail "claude has no auth login command"
grep -Fq 'Usage: agy login' "${HOME}/login.log" || fail "agy has no login command"
run_block 8
[[ "$(just run "cd ${HOME}/projects/my-project && claude --version" 2>/dev/null)" == *'(Claude Code)' ]] || fail "just run cannot start Claude Code in a project"
[[ "$(just run claude --version 2>/dev/null)" == *'(Claude Code)' ]] || fail "just run claude does not start Claude Code"
[[ "$(just run codex --version 2>/dev/null)" == codex-cli\ * ]] || fail "just run codex does not start Codex"
grep -Eq '^daemon_auto_start .* false$' <<<"$(just run codex features list 2>/dev/null)" || fail "Codex in the container uses the host's daemon state"
[[ "$(just run agy --version 2>/dev/null)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "just run agy does not start agy"
just docker exec as-host-user sh -c 'echo made >"${HOME}/work/made" && echo made >"${HOME}/.claude/made"'
for file in projects/made .claude/made; do
  [[ "$(stat -c %u "${HOME}/${file}")" == "$(id -u)" ]] || fail "${file} is not owned by the host user"
done
for command in 'just docker exec as-host-user sh -c "echo lost >&2; exit 3"' 'just run codex --no-such-flag'; do
  if output="$(eval "${command}" 2>&1 </dev/null)"; then fail "${command} succeeded"; fi
  grep -Eq '^lost$|no-such-flag.*found|unexpected argument' <<<"${output}" || fail "the output of a failing command is lost: ${command}"
done
status=0
output="$(just run shell -c 'echo lost >&2; exit 3' 2>&1 </dev/null)" || status=$?
[[ "${status}" == 3 && "${output}" == *lost* && "${output}" != *recipe* ]] || fail "just run shell does not pass on only the command's own failure"
for cli in claude codex agy; do
  if [[ "$(just run "${cli}" --no-such-flag 2>&1 </dev/null)" == *recipe* ]]; then fail "just run ${cli} adds its own error message"; fi
done
sandbox='codex sandbox -c "sandbox_mode=\"workspace-write\"" --'
[[ "$(just run shell -c "${sandbox} sh -c 'echo ok >sandboxed && cat sandboxed'" 2>/dev/null </dev/null)" == ok ]] || fail "the Codex sandbox does not start"
just run shell -c "! ${sandbox} touch \"\${HOME}/outside\" && ! ${sandbox} curl -sS -m 5 -o /dev/null https://github.com && curl -sS -m 30 -o /dev/null https://github.com" </dev/null || fail "the Codex sandbox does not limit writes and the network"
load_hello() {
  just run shell -c 'timeout 30 sh -c "until docker info >/dev/null 2>&1; do sleep 0.2; done" && docker load' <"${HOME}/hello.tar"
}
if docker image inspect hello-world >/dev/null 2>&1; then
  docker save -o "${HOME}/hello.tar" hello-world
  load_hello
fi
[[ "$(just docker exec as-host-user docker run --rm hello-world)" == *'Hello from Docker'* ]] || fail "the inner Docker cannot run a container"
if [[ ! -s "${HOME}/hello.tar" ]]; then just run shell -c 'docker save hello-world' >"${HOME}/hello.tar"; fi

mkdir -p "${HOME}/.config/gh"
printf 'github.com:\n    oauth_token: token-of-host\n    user: nobody\n    git_protocol: https\n' >"${HOME}/.config/gh/hosts.yml"
git config --global user.name fromHost
[[ "$(just docker exec as-host-user just --version 2>/dev/null)" == "$(just --version)" ]] || fail "the container's just is not the version this project pins"
github_login() { just docker exec as-host-user sh -c 'gh auth token; git config --global user.name; printf "protocol=https\nhost=github.com\n" | GIT_TERMINAL_PROMPT=0 git credential fill | grep password' 2>/dev/null </dev/null || true; }
echo '{"fromHost":true}' >"${HOME}/.claude.json"
run_block 6
rc4_settings separate
just run claude --version
grep -Fq '"./data/memory/gh"' setup.local.toml || fail "just run did not upgrade rc4 separate memory"
just docker exec as-host-user sh -c '! grep -qs fromHost "${HOME}/.claude.json" && [ ! -e "${HOME}/.claude/made" ] && echo own >"${HOME}/.claude/own"' ||
  fail "just setup memory separate uses the host's files"
[[ -z "$(github_login)" ]] || fail "just setup memory separate uses the host's GitHub login"
just docker stop
just setup memory shared
[[ "$(just run shell -c 'pwd; id -u' 2>/dev/null)" == "${HOME}/projects"$'\n'"$(id -u)" ]] || fail "just run shell does not start the container and open a shell in the workspace"
just docker exec as-host-user sh -c 'grep -q fromHost "${HOME}/.claude.json" && [ -e "${HOME}/.claude/made" ] && [ ! -e "${HOME}/.claude/own" ]' ||
  fail "just setup memory shared does not use the host's files"
[[ "$(github_login)" == $'token-of-host\nfromHost\npassword=token-of-host' ]] || fail "gh and git do not use the host's GitHub login"
[[ -e data/memory/claude/own && ! -e "${HOME}/.claude/own" ]] || fail "the separate memory was not kept in the checkout"
cp script/ci/fake_model.mjs "${HOME}/projects/"
project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
docker wait "${project}-devel-1" >"${HOME}/exit-code" &
watcher=$!
just run shell -s -- fake_model.mjs <script/ci/three_clis.sh || fail "concurrent CLIs did not commit in their own worktrees"
echo "be brief" | tee "${HOME}/.codex/AGENTS.md" >"${HOME}/.claude/CLAUDE.md"
provider='model_providers.fake={name="fake",base_url="http://127.0.0.1:8123/v1",wire_api="responses"}'
talk() {
  # shellcheck disable=SC2016
  just run shell -c 'node fake_model.mjs & trap "kill $!" EXIT; sleep 2
    provider="$1" && shift
    answered() { output="$("$@" 2>&1)"; echo "${output}"; grep -Fxq pong <<<"${output}"; }
    ask_codex() { answered codex exec --skip-git-repo-check -c model=fake -c model_provider=fake -c "${provider}" "$@"; }
    ask_claude() { ANTHROPIC_API_KEY=fake ANTHROPIC_BASE_URL=http://127.0.0.1:8123 answered claude -p "$@"; }
    eval "$1"' bash "${provider}" "$1" </dev/null
}
newest() { find "${HOME}/$1" -name '*.jsonl' -printf '%T@ %f\n' | sort -n | tail -n 1 | grep -oE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}'; }
talk 'ask_codex hi && ask_claude hi' || fail "the CLIs cannot talk to the test model"
codex_host="$(newest .codex/sessions)"
claude_host="$(newest .claude/projects)"
just docker stop
wait "${watcher}"
grep -Exq '0|143' "${HOME}/exit-code" || fail "the container did not exit on SIGTERM"
just setup memory login
talk "ask_codex hi && ask_claude hi" || fail "the CLIs cannot start a conversation with a separate login"
codex_own="$(newest .codex/sessions)"
claude_own="$(newest .claude/projects)"
talk "ask_codex resume ${codex_host} hi && ask_claude --resume ${claude_host} hi && codex archive ${codex_own} && codex unarchive ${codex_own} && codex archive ${codex_host} && codex unarchive ${codex_host}" ||
  fail "a separate login cannot continue or archive the host's conversations"
just docker stop
just setup memory shared
talk "ask_codex resume ${codex_host} hi && ask_codex resume ${codex_own} hi && ask_claude --resume ${claude_host} hi && ask_claude --resume ${claude_own} hi && codex archive ${codex_host}" ||
  fail "the host cannot continue a conversation after the container with a separate login used it"
if grep -rlF -e /run/host-home -e data/login "${HOME}/.codex" "${HOME}/.claude" "${HOME}/.gemini"; then fail "paths of the container are in the host's files"; fi
just docker stop
echo host-login | tee "${HOME}/.codex/auth.json" >"${HOME}/.claude/.credentials.json"
just setup memory login
just run shell -c 'echo own | codex login --with-api-key && codex mcp add shared -- true && [ -e "${HOME}/.claude/made" ] && [ ! -e "${HOME}/.claude/.credentials.json" ] && echo own-login >"${HOME}/.claude/.credentials.json"' </dev/null ||
  fail "just setup memory login does not share the settings or separate the logins"
just run shell -c "codex archive ${codex_own} && codex unarchive ${codex_own}" </dev/null || fail "codex archive does not work next to the host's login"
[[ "$(cat "${HOME}/.codex/auth.json" "${HOME}/.claude/.credentials.json")" == $'host-login\nhost-login' ]] || fail "logging in from the container changes the host's login"
grep -q 'mcp_servers.shared' "${HOME}/.codex/config.toml" || fail "settings changed in the container do not reach the host"
just docker stop
[[ "$(just run shell -c 'cat "${HOME}/.claude/.credentials.json"' 2>/dev/null </dev/null)" == own-login ]] || fail "the container's login is lost when it stops"
just docker stop
mkdir -p "${HOME}/.ssh" "${HOME}/extra" "${HOME}/.local/state/gh"
chmod 0700 "${HOME}/.ssh"
printf 'Host target\n  HostName from-host\n' >"${HOME}/.ssh/config"
echo extra >"${HOME}/extra/file"
just setup mount "${HOME}/.ssh" "/home/$(id -un)/.ssh"
just setup mount "${HOME}/extra" /mnt/extra ro
just setup mount | grep -Fxq "${HOME}/extra -> /mnt/extra (ro)" || fail "just setup mount does not list the mounts"
just run shell -c 'ssh -G target | grep -Fx "hostname from-host" && cat /mnt/extra/file && ! touch /mnt/extra/new' </dev/null || fail "just setup mount does not mount the directories"
just docker stop
just setup mount "${HOME}/.ssh" off
inventory() {
  (
    cd "${HOME}"
    find . \( -path ./ai_agent -o -path ./.claude -o -path ./.codex -o -path ./.gemini -o -path ./.local/state/gh/device-id \) -prune \
      -o -type f -printf '%p %U:%G %m ' -exec sha256sum {} \; -o -printf '%p %U:%G %m %l\n'
    sha256sum .codex/auth.json .claude/.credentials.json
  ) | sort
}
just setup home
for cli in claude codex agy; do ln -s /bin/false "${HOME}/.local/bin/${cli}"; done
for file in .bashrc .profile; do
  cat >"${HOME}/${file}" <<'RC'
export PATH="$HOME/.local/bin:$PATH"
export DOCKER_HOST=unix:///run/user/1000/docker.sock
export HISTFILE=/dev/null
RC
done
inventory >"/tmp/inventory.$$"
load_hello
just run shell -c 'set -e; mountpoint "${HOME}"; pwd; for cli in claude codex agy; do "${cli}" --version; done; git config --global user.name; gh auth token; printf "protocol=https\nhost=github.com\n" | GIT_TERMINAL_PROMPT=0 git credential fill; ssh -G target; cat /mnt/extra/file "${HOME}/.claude/.credentials.json"; echo changed >"${HOME}/.codex/auth.json"; docker run --rm --pull=never hello-world' </dev/null | tee "/tmp/home.$$" || fail "a command fails with the home mounted"
for line in "${HOME}/projects" fromHost token-of-host password=token-of-host 'hostname from-host' extra own-login; do
  grep -Fxq -- "${line}" "/tmp/home.$$" || fail "with the home mounted, there is no: ${line}"
done
for cli in claude codex agy; do just run "${cli}" --version </dev/null; done
probe='set -e; test -z "${DOCKER_HOST:-}"; docker info >/dev/null; claude --version; codex --version; agy --version'
just run "${probe}" </dev/null
just run shell -lc "${probe}" </dev/null
printf '%s\n' "${probe}" exit | just run shell -i
grep -Fq 'Hello from Docker' "/tmp/home.$$" || fail "the inner Docker does not work with the home mounted"
just docker stop
inventory | diff "/tmp/inventory.$$" - || fail "just setup home changes the host's files"
rm "/tmp/inventory.$$" "/tmp/home.$$"
just setup home off
just setup mount "${HOME}/extra" off
[[ -z "$(just setup mount)" ]] || fail "the mounts are not removed"
echo from-host >"${HOME}/projects/served"
echo host-login >"${HOME}/.codex/auth.json"
python3 -m http.server 18123 --bind 127.0.0.1 --directory "${HOME}/projects" >/dev/null 2>&1 &
server=$!
devel="$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
firewall() { docker run --rm -u root --network host --cap-add NET_ADMIN --entrypoint iptables-save "${devel}" | grep '^-' | sort; }
firewall >"/tmp/firewall.$$"
[[ -s "/tmp/firewall.$$" ]] || fail "cannot read the firewall rules"
cp setup.local.toml "/tmp/conf.$$"
just setup docker-data "${HOME}"
mode="$(just setup mode host)"
just run shell -c 'set -e; ! grep -x host-login "${HOME}/.codex/auth.json"; hostname; docker ps --format "{{.Names}}"; docker compose version; docker run --rm -v "${PWD}:/w:ro" hello-world; docker run --rm --entrypoint cat -v "${PWD}:/w:ro" "$1" /w/served; codex sandbox -c "sandbox_mode=\"workspace-write\"" -- sh -c "echo sandbox-ok; ps -e | wc -l; ! touch \"\${HOME}/outside\""; cat "${HOME}/.claude/.credentials.json"' bash "${devel}" </dev/null 2>&1 | tee "/tmp/mode.$$" || fail "a command fails in host mode"
if grep -Fq '"/var/lib/docker"' compose.host.yaml; then fail "host mode mounts the inner Docker data directory"; fi
container="$(docker ps -q --filter "label=com.docker.compose.project=$(sed -n 's/^PROJECT_NAME=//p' .env.generated)")"
for line in "$(hostname)" "$(docker inspect --format '{{slice .Name 1}}' "${container}")" from-host sandbox-ok own-login; do
  grep -Fxq -- "${line}" "/tmp/mode.$$" || fail "in host mode, there is no: ${line}"
done
[[ "$(docker inspect --format '{{.HostConfig.Privileged}} {{.HostConfig.CapAdd}}' "${container}")" == 'false []' ]] || fail "host mode gives the container privileges"
if [[ "${mode}" != *127.0.0.1* ]]; then
  [[ "$(just run shell -c 'curl -sS http://127.0.0.1:18123/served; ip -o link | cut -d " " -f 2' 2>/dev/null </dev/null)" == "$(echo from-host; ip -o link | cut -d ' ' -f 2)" ]] || fail "host mode does not use the host's network"
fi
firewall | diff "/tmp/firewall.$$" - || fail "host mode changes the host's firewall"
just docker stop
just setup mode host no-docker
printf 'probe:\n    #!/bin/sh\n    echo exec-ok\n' >"${HOME}/projects/justfile"
XDG_RUNTIME_DIR="/run/user/$(id -u)" just run shell -c 'just probe' </dev/null | grep -Fxq exec-ok || fail "no-docker sessions cannot run a shebang recipe"
just run shell -c '! docker ps && codex sandbox -c "sandbox_mode=\"workspace-write\"" -- sh -c "echo sandbox-ok"' </dev/null | grep -Fxq sandbox-ok || fail "host mode without Docker reaches a Docker, or the Codex sandbox does not start"
if grep -Fq '"/var/lib/docker"' compose.host.yaml; then fail "host mode mounts the inner Docker data directory"; fi
if [[ "$(docker info --format '{{.SecurityOptions}}')" != *name=rootless* ]] && just run shell -c 'sudo true' </dev/null; then fail "sudo works in host mode without Docker"; fi
just docker stop
[[ "$(cat "${HOME}/.codex/auth.json")" == host-login ]] || fail "host mode changes the host's login"
just setup mode container
just setup docker-data off
diff "/tmp/conf.$$" setup.local.toml || fail "just setup mode container does not restore the settings"
for before in none codex; do
  rm setup.local.toml
  if [[ "${before}" == codex ]]; then sed "s|\"\\\${HOME}/.codex\"|\"${HOME}/extra\"|" "/tmp/conf.$$" | tee "/tmp/own.$$" >setup.local.toml; fi
  echo >data/login/enabled
  just setup mode host
  just setup mode container
  if [[ "${before}" == none ]]; then
    [[ ! -e setup.local.toml ]] || fail "just setup mode container leaves settings behind"
    touch setup.local.toml
  else
    grep -Fq "\"${HOME}/extra\"" setup.local.toml || fail "the test did not set a mount of its own"
    diff "/tmp/own.$$" setup.local.toml || fail "just setup mode container does not restore the user's own mounts"
    echo custom >"${HOME}/extra/marker"
    just setup memory separate 2>"${HOME}/memory.log"
    grep -Fq "/.codex is not separated (custom source: ${HOME}/extra)" "${HOME}/memory.log" || fail "missing custom Codex mount warning"
    just run shell -c 'grep -Fxq custom "${HOME}/.codex/marker"' </dev/null || fail "separate replaced the custom Codex mount"
    just docker stop
  fi
done
cp "/tmp/conf.$$" setup.local.toml
./script/setup.sh apply
load_hello
[[ "$(just run shell -c 'docker run --rm hello-world; mountpoint "${HOME}"' 2>/dev/null </dev/null)" == *'Hello from Docker'*'is not a mountpoint'* ]] || fail "just setup mode container does not restore the original mode"
just docker stop
rm "/tmp/firewall.$$" "/tmp/mode.$$" "/tmp/conf.$$" "/tmp/own.$$"
rm "${HOME}/.codex/auth.json" "${HOME}/.claude/.credentials.json"
just setup memory shared
echo host >"${HOME}/.codex/host-mark"
run_block 7 | tee "${HOME}/profile.log"
grep -Fq '(Claude Code)' "${HOME}/profile.log" || fail "just in does not start Claude Code"
grep -Fxq "${HOME}/projects/work_ws" "${HOME}/profile.log" || fail "a profile does not start in its own workspace"
if grep -q host-mark "${HOME}/profile.log"; then fail "a separate profile uses the host's logins"; fi
[[ "$(stat -c %u "${HOME}/projects/work_ws/made")" == "$(id -u)" ]] || fail "a profile writes files as another user"
just setup herdr on
output="$(HERDR_ENV=1 HERDR_SOCKET_PATH="${HOME}/herdr/herdr.sock" just run claude --version 2>&1 </dev/null)"
[[ "${output}" == *'without this herdr'*'(Claude Code)'* ]] || fail "just run does not start a CLI when herdr is missing in the container"
just setup herdr off
output="$(HERDR_ENV=1 HERDR_SOCKET_PATH="${HOME}/herdr/herdr.sock" just run claude --version 2>&1 </dev/null)"
[[ "${output}" != *herdr* ]] || fail "just setup herdr off does not turn herdr off"
just docker stop
mkdir -m 0700 "${HOME}/runtime"
just setup sessions on
[[ "$(XDG_RUNTIME_DIR="${HOME}/runtime" just run shell -c 'touch "${XDG_RUNTIME_DIR}/cc-socks/made"; (( $$ > 1000 )) && echo "${XDG_RUNTIME_DIR}"' 2>/dev/null </dev/null)" == "${HOME}/runtime" ]] || fail "just setup sessions does not share the host's runtime directory, or the pids start at 1"
[[ "$(stat -c %u "${HOME}/runtime/cc-socks/made")" == "$(id -u)" ]] || fail "the container writes sockets as another user"
printf 'hello:\n    #!/bin/sh\n    echo shebang\n' >"${HOME}/projects/justfile"
[[ "$(XDG_RUNTIME_DIR="${HOME}/runtime" just run shell -c 'just hello' 2>/dev/null </dev/null)" == shebang ]] || fail "just cannot use the runtime directory in the container"
just setup sessions off
just docker stop
just run shell -c true
[[ "$(just in abc shell -c '[ -e "${HOME}/.codex/host-mark" ] && pwd' 2>/dev/null)" == "${HOME}/projects/abc_ws" ]] || fail "a shared profile does not use its workspace and the host's files"
just in abc stop
[[ -n "$(docker ps -q --filter "label=com.docker.compose.project=$(sed -n 's/^PROJECT_NAME=//p' .env.generated)")" ]] || fail "stopping a profile stops the default container"
run_block 5
[[ "$(cat "${HOME}/projects/my-project/where")" == "${HOME}/projects/my-project" ]] || fail "a CLI in a project does not start there"
project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
image="$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/${project}:devel"
just in abc shell -c true
run_block 9
[[ -z "$(docker ps -aq --filter "name=^${project}-")" ]] || fail "the cleanup left a container"
run_block 10
if output="$(just run shell -c true 2>&1 </dev/null)"; then fail "just run works without an image"; fi
[[ "${output}" == *'just docker build'* ]] || fail "just run does not ask for a build when the image is missing"
if docker image inspect "${image}" >/dev/null 2>&1; then fail "the cleanup left the image"; fi
[[ -e "${HOME}/ai_agent/setup.local.toml" && -e "${HOME}/.claude/made" ]] || fail "the cleanup removed user files"
cleaned=1
echo "readme_check: ok"
