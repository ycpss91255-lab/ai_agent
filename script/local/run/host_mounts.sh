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
add() {
  local path json=()
  for path in "$1" "$2"; do
    path="${path//\\/\\\\}"
    path="${path//\"/\\\"}"
    json+=("\"${path//\$/\$\$}\"")
  done
  volumes+=("{\"type\":\"bind\",\"source\":${json[0]},\"target\":${json[1]}${3:+,\"read_only\":true}}")
}

if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then add "${SSH_AUTH_SOCK}" "${SSH_AUTH_SOCK}"; fi
if [[ -e data/herdr && "${HERDR_ENV:-}" == 1 && -S "${HERDR_SOCKET_PATH:-}" ]]; then
  herdr="${HERDR_BIN_PATH:-$(command -v herdr || true)}"
  if [[ -x "${herdr}" ]]; then
    add "${HERDR_SOCKET_PATH%/*}" "${HERDR_SOCKET_PATH%/*}" ro
    add "${herdr}" /usr/local/bin/herdr ro
  fi
fi
settings="${HOME}/.config/ccstatusline"
if [[ -d "${settings}" ]] && ! grep -Fqs "\"${root}/memory/host-claude\"" "${state}/setup.local.toml"; then
  add "${settings}" "${home}/.config/ccstatusline"
fi
environment=""
while read -r cli; do
  case "${cli}" in
    claude) name=claude environment="\"CLAUDE_CONFIG_DIR\":\"${home}/.claude\"" ;;
    codex) name=codex ;;
    agy) name=gemini ;;
    *) continue ;;
  esac
  mkdir -p "${root}/login/${name}"
  chmod 0700 "${root}/login/${name}"
  add "${HOME}/.${name}" "/run/host-home/.${name}"
  add "${PWD}/${root#./}/login/${name}" "${home}/.${name}"
done < <(cat "${root}/login/enabled" 2>/dev/null || true)
IFS=,
printf '{"services":{"devel":{"volumes":[%s],"environment":{%s}}}}\n' "${volumes[*]:-}" "${environment}" >"${state}/compose.host.yaml"
