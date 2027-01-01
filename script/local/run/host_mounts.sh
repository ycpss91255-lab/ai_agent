#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
root=./data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  state="data/profile/${AI_AGENT_PROFILE}"
  root="./${state}"
fi
volumes=()
add() {
  local path json=()
  for path in "$1" "$2"; do
    path="${path//\\/\\\\}"
    path="${path//\"/\\\"}"
    json+=("\"${path//\$/\$\$}\"")
  done
  volumes+=("{\"type\":\"bind\",\"source\":${json[0]},\"target\":${json[1]},\"bind\":{\"create_host_path\":false}}")
}

if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then add "${SSH_AUTH_SOCK}" "${SSH_AUTH_SOCK}"; fi
settings="${HOME}/.config/ccstatusline"
if [[ -d "${settings}" ]] && ! grep -Fqs "\"${root}/memory/host-claude\"" "${state}/setup.local.toml"; then
  add "${settings}" "/home/$(sed -n 's/^USER_NAME=//p' "${state}/.env.generated")/.config/ccstatusline"
fi
IFS=,
printf '{"services":{"devel":{"volumes":[%s]}}}\n' "${volumes[*]:-}" >"${state}/compose.host.yaml"
