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
declare -A mounts=() sources=()
targets=()
json() {
  local value="${1//\\/\\\\}"
  value="${value//\"/\\\"}"
  printf '"%s"' "${value//\$/\$\$}"
}
add() {
  [[ -n "${mounts["$2"]:-}" ]] || targets+=("$2")
  sources["$2"]="$1"
  mounts["$2"]="{\"type\":\"bind\",\"source\":$(json "$1"),\"target\":$(json "$2")${3:+,\"read_only\":true},\"bind\":{\"create_host_path\":false}}"
}
separate_memory() { grep -Fqs "\"${root}/memory/host-claude\"" "${state}/setup.local.toml"; }

environment=()
service=""
docker_config=/tmp/.docker
no_sudo=""
if [[ -e "${root}/mode" ]]; then
  options=" $(sed -n 's/^options=//p' "${root}/mode") "
  security='"seccomp=unconfined","apparmor=unconfined"'
  [[ "${options}" == *" no-network "* ]] || service+=',"network_mode":"host","networks":!reset null,"ports":!reset null'
  endpoint=unix:///var/run/docker.sock
  if [[ "${options}" != *" no-docker "* ]]; then
    endpoint="$(docker context inspect --format '{{.Endpoints.docker.Host}}')"
    socket="${endpoint#unix://}"
    if [[ "${endpoint}" != unix://* || ! -S "${socket}" ]]; then
      echo "just run: the Docker of this host, ${endpoint}, is not a local socket; start without it: '${setup} mode host no-docker'" >&2
      exit 1
    fi
    add "${socket}" "${socket}"
    add /tmp /tmp
    docker="$(realpath -- "$(command -v docker)")"
    if [[ "${docker##*/}" == docker ]]; then add "${docker}" /usr/local/bin/docker ro; fi
    for dir in /usr/{local/,}lib{,exec}/docker/cli-plugins; do
      if [[ -d "${dir}" ]]; then add "${dir}" "${dir}" ro; fi
    done
    security+=',"systempaths=unconfined"'
    service+=",\"group_add\":[\"$(stat -Lc %g "${socket}")\"]"
    docker_config=/var/tmp/.docker
    grep -Eqs '"(credsStore|credHelpers)"' "${HOME}/.docker/config.json" || docker_config=""
  elif [[ "$(docker info --format '{{.SecurityOptions}}')" != *name=rootless* ]]; then
    security+=',"no-new-privileges:true"'
    no_sudo=1
  fi
  service+=",\"privileged\":false,\"security_opt\":[${security}]"
  environment+=("\"DOCKER_HOST\":$(json "${endpoint}")")
fi
if [[ -e "${root}/home" ]]; then add "${HOME}" "${home}"; fi
if [[ -S "${SSH_AUTH_SOCK:-}" ]]; then add "${SSH_AUTH_SOCK}" "${SSH_AUTH_SOCK}"; fi
if [[ "${HERDR_ENV:-}" == 1 && -S "${HERDR_SOCKET_PATH:-}" ]] && ./script/local/run/enabled.sh herdr; then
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
while IFS=$'\t' read -r mode source target; do
  if [[ ! -d "${source}" ]]; then
    echo "just run: the mounted directory ${source} does not exist; remove it with '${setup} mount $(printf '%q' "${source}") off'" >&2
    exit 1
  fi
  if [[ "${mode}" == ro ]]; then add "${source}" "${target}" ro; else add "${source}" "${target}"; fi
done < <(cat "${root}/mounts" 2>/dev/null || true)
if ./script/local/run/enabled.sh sessions; then
  sockets="${XDG_RUNTIME_DIR:-/tmp}"
  sockets="${sockets%/}/cc-socks"
  if (umask 077 && mkdir -p "${sockets}" "${HOME}/.claude/sessions") && [[ -O "${sockets}" ]]; then
    add "${sockets}" "${sockets}"
    if separate_memory; then
      (umask 077 && mkdir -p "${root}/memory/claude/sessions")
      add "${HOME}/.claude/sessions" "${home}/.claude/sessions"
    fi
    if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then environment+=("\"XDG_RUNTIME_DIR\":$(json "${XDG_RUNTIME_DIR}")"); fi
    if [[ -n "${no_sudo}" && "${XDG_RUNTIME_DIR:-}" == /run/* ]]; then
      ids="$(sed -n 's/^USER_\([UG]ID\)=/\L\1=/p' "${state}/.env.generated" | sort -r | paste -sd ,)"
      service+=",\"tmpfs\":[$(json "${XDG_RUNTIME_DIR%/}:${ids},mode=0700")]"
    fi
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
if [[ -e "${root}/home" ]]; then
  override='!override '
  service+=',"working_dir":"${WS_PATH}"'
  [[ -z "${docker_config}" ]] || environment+=("\"DOCKER_CONFIG\":\"${docker_config}\"")
  environment+=(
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

declare -A mounted=()
on_host() {
  local path="$1"
  below=""
  host=""
  while [[ -n "${path}" ]]; do
    if [[ -n "${mounted["${path}"]+set}" ]]; then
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
    echo "just run: ${missing} does not exist, and mounting ${target} would create it on the host; create it first, or remove the mount" >&2
    exit 1
  fi
  mounted["${reached}"]="${sources["${target}"]}"
done < <(for target in "${!sources[@]}"; do slashes="${target//[^\/]/}"; printf '%s\t%s\n' "${#slashes}" "${target}"; done | LC_ALL=C sort -n)
for target in "${targets[@]}"; do volumes+=("${mounts["${target}"]}"); done
IFS=,
printf '{"services":{"devel":{"volumes": %s[%s],"environment":{%s}%s}}}\n' \
  "${override}" "${volumes[*]:-}" "${environment[*]:-}" "${service}" >"${state}/compose.host.yaml"
