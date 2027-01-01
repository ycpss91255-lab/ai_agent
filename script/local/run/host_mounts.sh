#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
root=./data
setup='just setup'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  state="data/profile/${AI_AGENT_PROFILE}"
  root="./${state}"
  setup="just in ${AI_AGENT_PROFILE}"
fi
user="$(sed -n 's/^USER_NAME=//p' "${state}/.env.generated")"
workspace="$(sed -n 's/^WS_PATH=//p' "${state}/.env.generated")"
home="/home/${user}"
declare -A mounts=()
targets=()
add() {
  local path json=()
  for path in "$1" "$2"; do
    path="${path//\\/\\\\}"
    path="${path//\"/\\\"}"
    json+=("\"${path//\$/\$\$}\"")
  done
  [[ -n "${mounts["$2"]:-}" ]] || targets+=("$2")
  mounts["$2"]="{\"type\":\"bind\",\"source\":${json[0]},\"target\":${json[1]}${3:+,\"read_only\":true},\"bind\":{\"create_host_path\":false}}"
}

if [[ -e "${root}/home" ]]; then add "${HOME}" "${home}"; fi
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
while IFS=$'\t' read -r mode source target; do
  if [[ ! -d "${source}" ]]; then
    echo "just run: the mounted directory ${source} does not exist; remove it with '${setup} mount ${source} off'" >&2
    exit 1
  fi
  if [[ "${mode}" == ro ]]; then add "${source}" "${target}" ro; else add "${source}" "${target}"; fi
done < <(cat "${root}/mounts" 2>/dev/null || true)
environment=()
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

volumes=()
override=""
service=""
if [[ -e "${root}/home" ]]; then
  override='!override '
  service=',"working_dir":"${WS_PATH}"'
  environment+=(
    '"DOCKER_CONFIG":"/tmp/.docker"'
    '"GIT_CONFIG_COUNT":"1"'
    '"GIT_CONFIG_KEY_0":"credential.https://github.com.helper"'
    '"GIT_CONFIG_VALUE_0":"!/usr/bin/gh auth git-credential"'
  )
  inside=("${targets[@]}")
  while IFS= read -r mount; do
    [[ "${mount}" == \"* ]] || mount="\"${mount}\""
    target="${mount#*:}"
    target="${target%\"}"
    target="${target%%:*}"
    target="${target//'${USER_NAME}'/"${user}"}"
    target="${target//'${WS_PATH}'/"${workspace}"}"
    target="${target//'${HOME}'/"${HOME}"}"
    if [[ "${target}" == "${home}/work" || -n "${mounts["${target}"]:-}" ]]; then continue; fi
    volumes+=("${mount}")
    inside+=("${target}")
  done < <(sed -n '/^  devel:$/,/^$/{/^    volumes:$/,/^    [a-z]/s/^      - //p}' "${state}/compose.yaml")
  for target in "${inside[@]}"; do
    path="${HOME}${target#"${home}"}"
    if [[ "${target}" == "${home}/"* && ! -e "${path}" ]]; then
      echo "just run: ${path} does not exist, and mounting ${target} would create it in your home; create it first, or remove the mount" >&2
      exit 1
    fi
  done
fi
for target in "${targets[@]}"; do volumes+=("${mounts["${target}"]}"); done
IFS=,
printf '{"services":{"devel":{"volumes": %s[%s],"environment":{%s}%s}}}\n' \
  "${override}" "${volumes[*]:-}" "${environment[*]:-}" "${service}" >"${state}/compose.host.yaml"
