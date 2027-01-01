#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
preview="${1:-}"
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
  chosen["${target}"]=1
  if [[ "${mode}" == ro ]]; then add "${source}" "${target}" ro; else add "${source}" "${target}"; fi
done < <(cat "${root}/mounts" 2>/dev/null || true)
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
        [[ -n "${chosen["${home}/$1/${name}"]:-}" ]] || add "${entry}" "${home}/$1/${name}"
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
messages=""
if ./script/local/run/enabled.sh sessions; then
  sockets="${XDG_RUNTIME_DIR:-/tmp}"
  sockets="${sockets%/}/cc-socks"
  if [[ "${preview}" == --preview ]] || { (umask 077 && mkdir -p "${sockets}" "${HOME}/.claude/sessions") && [[ -O "${sockets}" ]]; }; then
    messages=.claude/sessions
    add "${sockets}" "${sockets}"
    if separate_memory; then
      [[ "${preview}" == --preview ]] || (umask 077 && mkdir -p "${root}/memory/claude/sessions")
      add "${HOME}/.claude/sessions" "${home}/.claude/sessions"
    fi
    if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then environment+=("\"XDG_RUNTIME_DIR\":$(json "${XDG_RUNTIME_DIR}")"); fi
    if [[ -n "${no_sudo}" && "${XDG_RUNTIME_DIR:-}" == /run/* ]]; then
      ids="$(sed -n 's/^USER_\([UG]ID\)=/\L\1=/p' "${state}/.env.generated" | sort -r | paste -sd ,)"
      service+=",\"tmpfs\":[$(json "${XDG_RUNTIME_DIR%/}:${ids},mode=0700,exec")]"
    fi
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
    [[ "${preview}" != --preview ]] || continue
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
  if [[ -d "${HOME}/.ai-agent-one-directory" ]]; then
    workspace="$(sed -n 's/^WS_PATH=//p' "${state}/.env.generated")"
    if [[ "${workspace}" == "${home}/"* ]]; then
      echo "just run: mounting the private home hides ${workspace}. This combination is unsupported. Run '${setup} home off' or use a workspace outside ${home}." >&2
      exit 1
    fi
  fi
  override='!override '
  service+=',"working_dir":"${WS_PATH}"'
  [[ -z "${docker_config}" ]] || environment+=("\"DOCKER_CONFIG\":\"${docker_config}\"")
  environment+=(
    '"GIT_CONFIG_COUNT":"1"'
    '"GIT_CONFIG_KEY_0":"credential.https://github.com.helper"'
    '"GIT_CONFIG_VALUE_0":"!/usr/bin/gh auth git-credential"'
  )
fi
if [[ ! -e "${root}/mode" && -f "${root}/docker-data" ]]; then
  config="$(./script/local/run/compose.sh --base-only config devel)"
  docker_host="$(sed -n 's/^      DOCKER_HOST: *//p' <<<"${config}")"
  if [[ -n "${docker_host}" && "${docker_host}" != '""' && "${docker_host}" != "''" && "${docker_host}" != null ]]; then
    echo "just run: DOCKER_HOST is set in the container; skipping the docker-data mount" >&2
  else
    dir="$(<"${root}/docker-data")"
    name="ai-agent-${AI_AGENT_PROFILE:+profile-}${AI_AGENT_PROFILE:-default}"
    if [[ "${dir}" != /*/"${name}" || ! -d "${dir}" || -L "${dir}" || ( -x "${dir}" && ! -f "${dir}/.ai-agent-docker" ) ]]; then
      echo "just run: missing or unmanaged Docker data directory: ${dir}" >&2
      exit 1
    fi
    fs="$(findmnt -n -o FSTYPE -T "${dir}")"
    case "${fs}" in
      nfs* | cifs | smb* | 9p | ceph | fuse.* | lustre | afs)
        echo "just run: ${dir} is on ${fs}; overlay2 requires local storage" >&2
        exit 1 ;;
    esac
    for target in "${targets[@]}"; do
      if [[ "${target}/" == /var/lib/docker/* ]]; then
        echo "just run: ${target} conflicts with docker-data" >&2
        exit 1
      fi
    done
    add "${dir}" /var/lib/docker
    service+=",\"entrypoint\":[\"/usr/local/bin/docker-data\",\"start\",$(json "${name}")]"
  fi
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
emit() {
  for target in "${targets[@]}"; do volumes+=("${mounts["${target}"]}"); done
  IFS=,
  printf '{"services":{"devel":{"command":["sleep","infinity"],"volumes": %s[%s],"environment":{%s}%s}}}\n' \
    "${override}" "${volumes[*]:-}" "${environment[*]:-}" "${service}"
}

if [[ "${preview}" == --preview ]]; then
  emit
  exit
fi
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
emit >"${state}/compose.host.yaml"
