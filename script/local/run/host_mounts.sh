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
home="/home/${user}"
declare -A mounts=() sources=() chosen=()
targets=()
add() {
  local path json=()
  for path in "$1" "$2"; do
    path="${path//\\/\\\\}"
    path="${path//\"/\\\"}"
    json+=("\"${path//\$/\$\$}\"")
  done
  [[ -n "${mounts["$2"]:-}" ]] || targets+=("$2")
  sources["$2"]="$1"
  mounts["$2"]="{\"type\":\"bind\",\"source\":${json[0]},\"target\":${json[1]}${3:+,\"read_only\":true},\"bind\":{\"create_host_path\":false}}"
}

if [[ -e "${root}/home" ]]; then add "${HOME}" "${home}"; fi
if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then add "${SSH_AUTH_SOCK}" "${SSH_AUTH_SOCK}"; fi
settings="${HOME}/.config/ccstatusline"
if [[ -d "${settings}" ]] && ! grep -Fqs "\"${root}/memory/host-claude\"" "${state}/setup.local.toml"; then
  add "${settings}" "${home}/.config/ccstatusline"
fi
while IFS=$'\t' read -r mode source target; do
  if [[ ! -d "${source}" ]]; then
    echo "just run: the mounted directory ${source} does not exist; remove it with '${setup} mount $(printf '%q' "${source}") off'" >&2
    exit 1
  fi
  chosen["${target}"]=1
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

expand() {
  local name value
  expanded="$1"
  while [[ "${expanded}" =~ \$\{([A-Za-z_][A-Za-z0-9_]*)(:?-([^}]*))?\} ]]; do
    name="${BASH_REMATCH[1]}"
    value="$(sed -n "s/^${name}=//p" "${state}/.env.generated")"
    value="${value:-${!name:-${BASH_REMATCH[3]}}}"
    expanded="${expanded/"${BASH_REMATCH[0]}"/"${value}"}"
  done
}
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
fi
while IFS= read -r mount; do
  [[ "${mount}" == \"* ]] || mount="\"${mount}\""
  expand "${mount:1:-1}"
  source="${expanded%%:*}"
  target="${expanded#*:}"
  target="${target%%:*}"
  if [[ -n "${override}" && "${target}" == "${home}/work" || -n "${mounts["${target}"]:-}" ]]; then continue; fi
  case "${source}" in
    /*) ;;
    .*) source="${state}/${source}" ;;
    \~/*) source="${HOME}/${source#*/}" ;;
    *) source="" ;;
  esac
  sources["${target}"]="${source}"
  [[ -z "${override}" ]] || volumes+=("${mount}")
done < <(sed -n '/^  devel:$/,/^$/{/^    volumes:$/,/^    [a-z]/s/^      - //p}' "${state}/compose.yaml" 2>/dev/null || true)

declare -A mounted=() origin=()
on_host() {
  local path="$1"
  below=""
  host=""
  cover=""
  while [[ -n "${path}" ]]; do
    if [[ -n "${mounted["${path}"]+set}" ]]; then
      cover="${origin["${path}"]}"
      host="${mounted["${path}"]:+${mounted["${path}"]}${below}}"
      return
    fi
    below="/${path##*/}${below}"
    path="${path%/*}"
  done
}
follow() {
  local rest="$1" part link links=0
  reached=""
  while [[ -n "${rest}" ]]; do
    part="${rest%%/*}"
    if [[ "${rest}" == */* ]]; then rest="${rest#*/}"; else rest=""; fi
    case "${part}" in
      "" | .) continue ;;
      ..) reached="${reached%/*}"; continue ;;
    esac
    reached+="/${part}"
    on_host "${reached}"
    if [[ -n "${host}" && -n "${below}" && -L "${host}" ]] && (( ++links <= 40 )); then
      link="$(readlink -- "${host}")"
      if [[ "${link}" == /* ]]; then reached=""; else reached="${reached%/*}"; fi
      rest="${link}/${rest}"
    elif [[ -n "${host}" && ! -e "${host}" ]]; then
      missing="${host}${rest:+/${rest%/}}"
      return 1
    fi
  done
}
while IFS=$'\t' read -r _ target; do
  if ! follow "${target}"; then
    hint="create it with 'mkdir -p $(printf '%q' "${missing}")'"
    for choice in "${target}" "${cover}"; do
      if [[ -n "${choice}" && -n "${chosen["${choice}"]:-}" ]]; then
        hint+=", or remove the mount with '${setup} mount $(printf '%q' "${choice}") off'"
        break
      fi
    done
    echo "just run: ${missing} does not exist, and mounting ${target} would create it on the host; ${hint}" >&2
    exit 1
  fi
  mounted["${reached}"]="${sources["${target}"]}"
  origin["${reached}"]="${target}"
done < <(for target in "${!sources[@]}"; do slashes="${target//[^\/]/}"; printf '%s\t%s\n' "${#slashes}" "${target}"; done | LC_ALL=C sort -n)
for target in "${targets[@]}"; do volumes+=("${mounts["${target}"]}"); done
IFS=,
printf '{"services":{"devel":{"volumes": %s[%s],"environment":{%s}%s}}}\n' \
  "${override}" "${volumes[*]:-}" "${environment[*]:-}" "${service}" >"${state}/compose.host.yaml"
