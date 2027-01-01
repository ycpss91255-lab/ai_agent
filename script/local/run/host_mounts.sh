#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
root=./data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  state="data/profile/${AI_AGENT_PROFILE}"
  root="./${state}"
fi
home="/home/$(sed -n 's/^USER_NAME=//p' "${state}/.env.generated")"
volumes=()
json() {
  local value="${1//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '"%s"' "${value//\$/\$\$}"
}
add() {
  volumes+=("{\"type\":\"bind\",\"source\":$(json "$1"),\"target\":$(json "$2"),\"bind\":{\"create_host_path\":false}${3:+,\"read_only\":true}}")
}
separate_memory() { grep -Fqs "\"${root}/memory/host-claude\"" "${state}/setup.local.toml"; }

if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then add "${SSH_AUTH_SOCK}" "${SSH_AUTH_SOCK}"; fi
if [[ -e data/herdr && "${HERDR_ENV:-}" == 1 && -S "${HERDR_SOCKET_PATH:-}" ]]; then
  herdr="${HERDR_BIN_PATH:-$(command -v herdr || true)}"
  if [[ -x "${herdr}" ]] && dir="$(./script/local/run/herdr_dir.sh 2>/dev/null)"; then
    add "${dir}" "${dir}" ro
    add "${herdr}" /usr/local/bin/herdr ro
  fi
fi
settings="${HOME}/.config/ccstatusline"
if [[ -d "${settings}" ]] && ! separate_memory; then
  add "${settings}" "${home}/.config/ccstatusline"
fi
kept_apart() {
  case "$1" in
    .claude/.credentials.json | .claude/.claude.json | .claude/backups | .claude/remote-settings.json* | .claude/policy-limits.json* | \
      .codex/auth.json* | .codex/auth.lock | .codex/.credentials.json | .codex/secrets | .codex/*.sqlite* | \
      .gemini/oauth_creds.json | .gemini/google_accounts.json | .gemini/antigravity-cli | */antigravity-oauth-token | *-wal | *-shm) return 0 ;;
  esac
  return 1
}
disposable() {
  case "$1" in
    */tmp | */.tmp | */cache | */log | *.log | */debug | */telemetry | */statsig | */crashes | */builtin | */installation_id | \
      .claude/sessions | .claude/session-env | .claude/shell-snapshots | .codex/shell_snapshots | .codex/.sandbox_migration | .codex/version.json | .codex/models_cache.json) return 0 ;;
  esac
  return 1
}
share() {
  local name entry target link both=() own="${root}/login/${1#.}"
  mkdir -p "${own}"
  chmod 0700 "${own}"
  for name in $2; do
    [[ -e "${HOME}/$1/${name}" || -L "${HOME}/$1/${name}" ]] || (umask 077 && mkdir -p "${HOME}/$1/${name}")
  done
  for entry in "${own}"/*; do
    if [[ -L "${entry}" ]]; then rm -- "${entry}"; fi
  done
  for name in $3; do
    [[ -e "${own}/${name}" || -e "${HOME}/$1/${name}" || -L "${HOME}/$1/${name}" ]] || ln -s "/run/host-home/$1/${name}" "${own}/${name}"
  done
  for entry in "${HOME}/$1"/*; do
    name="${entry##*/}"
    target="${own}/${name}"
    if kept_apart "$1/${name}"; then continue; fi
    if [[ -d "${entry}" && ! -L "${entry}" ]]; then
      if [[ "$1/${name}" != "${messages}" && -e "${target}" && -n "$(find "${target}" -maxdepth 0 ! \( -type d -empty \))" ]]; then
        both+=("${name}")
      else
        mkdir -p "${target}"
        add "${entry}" "${home}/$1/${name}"
      fi
    elif [[ -e "${target}" ]]; then
      both+=("${name}")
    else
      link="/run/host-home/$1/${name}"
      if [[ -L "${entry}" ]]; then link="$(readlink -- "${entry}")"; fi
      ln -s -- "${link}" "${target}"
    fi
  done
  for name in "${!both[@]}"; do
    if disposable "$1/${both[name]}"; then unset 'both[name]'; fi
  done
  if (( ${#both[@]} )); then
    echo "just run: ${own#./} and ~/$1 both have: ${both[*]}. The container uses its own; delete them in ${own#./} to use the host's." >&2
  fi
}
environment=()
messages=""
if [[ -e data/sessions ]]; then
  sockets="${XDG_RUNTIME_DIR:-/tmp}"
  sockets="${sockets%/}/cc-socks"
  if (umask 077 && mkdir -p "${sockets}" "${HOME}/.claude/sessions") && [[ -O "${sockets}" ]]; then
    messages=.claude/sessions
    add "${sockets}" "${sockets}"
    if separate_memory; then
      (umask 077 && mkdir -p "${root}/memory/claude/sessions")
      add "${HOME}/.claude/sessions" "${home}/.claude/sessions"
    fi
    if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then environment+=("\"XDG_RUNTIME_DIR\":$(json "${XDG_RUNTIME_DIR}")"); fi
  else
    echo "just run: the sessions in this container cannot be reached: ${sockets} is not usable" >&2
  fi
fi
if [[ -s "${root}/login/enabled" ]]; then
  shopt -s nullglob dotglob
  while read -r cli; do
    case "${cli}" in
      claude)
        name=claude
        environment+=("\"CLAUDE_CONFIG_DIR\":\"${home}/.claude\"")
        ;;
      codex)
        name=codex
        environment+=('"CODEX_SQLITE_HOME":"/run/host-home/.codex"')
        ;;
      agy) name=gemini ;;
      *) continue ;;
    esac
    add "${HOME}/.${name}" "/run/host-home/.${name}"
    add "${PWD}/${root#./}/login/${name}" "${home}/.${name}"
    case "${name}" in
      claude) share .claude "projects plugins skills agents commands plans tasks file-history" "settings.json CLAUDE.md history.jsonl keybindings.json" ;;
      codex) share .codex "sessions archived_sessions memories skills plugins rules thread-writer-locks" "config.toml AGENTS.md history.jsonl session_index.jsonl" ;;
      gemini)
        share .gemini "antigravity-cli config" "GEMINI.md"
        share .gemini/antigravity-cli "conversations brain" "settings.json history.jsonl conversation_summaries.db"
        ;;
    esac
  done <"${root}/login/enabled"
fi
IFS=,
printf '{"services":{"devel":{"volumes":[%s],"environment":{%s}}}}\n' "${volumes[*]:-}" "${environment[*]:-}" >"${state}/compose.host.yaml"
