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
environment=()
if [[ -e data/sessions ]]; then
  sockets="${XDG_RUNTIME_DIR:-/tmp}"
  sockets="${sockets%/}/cc-socks"
  if (umask 077 && mkdir -p "${sockets}" "${HOME}/.claude/sessions") && [[ -O "${sockets}" ]]; then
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
  for name in .claude .codex .gemini .agents; do add "${HOME}/${name}" "/run/host-home/${name}"; done
  while read -r cli; do
    case "${cli}" in
      claude) name=claude environment+=("\"CLAUDE_CONFIG_DIR\":\"${home}/.claude\"") ;;
      codex) name=codex ;;
      agy) name=gemini ;;
      *) continue ;;
    esac
    mkdir -p "${root}/login/${name}"
    chmod 0700 "${root}/login/${name}"
    add "${PWD}/${root#./}/login/${name}" "${home}/.${name}"
  done <"${root}/login/enabled"
fi
IFS=,
printf '{"services":{"devel":{"volumes":[%s],"environment":{%s}}}}\n' "${volumes[*]:-}" "${environment[*]:-}" >"${state}/compose.host.yaml"
