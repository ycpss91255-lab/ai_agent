#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
command_cli() {
  local line="$1" token at_command=1
  local word="^([^[:space:];&|()'\"\\\\]|'[^']*'|\"([^\"\\\\]|\\\\.)*\"|\\\\.)+"
  while [[ -n "${line}" ]]; do
    case "${line}" in
      [\;\&\|\(\)$'\n']*) at_command=1 ;;
      [[:space:]]*) ;;
      '#'*)
        [[ "${line}" == *$'\n'* ]] || break
        line="${line#*$'\n'}"
        at_command=1
        continue
        ;;
      *)
        [[ "${line}" =~ ${word} ]] || break
        token="${BASH_REMATCH[0]}"
        line="${line:${#token}}"
        if (( at_command )); then
          case "${token}" in
            exec | command | env | '!' | [a-zA-Z_]*=*) ;;
            claude | */claude | codex | */codex | agy | */agy)
              echo "${token##*/}"
              return
              ;;
            *) at_command=0 ;;
          esac
        fi
        continue
        ;;
    esac
    line="${line:1}"
  done
}

cli=
case "${1:-}" in
  claude | codex | agy) cli="$1" ;;
  shell) shift; set -- as-host-user bash "$@" ;;
  as-host-user) ;;
  *)
    if (( $# != 1 )); then
      echo 'usage: just run claude|codex|agy|shell [ARGS...] or just run "COMMAND"'
      (( $# == 0 )) && exit 0
      exit 2
    fi
    set -- as-host-user bash -c -- "$1" 'just run (container, check mounts with just setup mount)'
    ;;
esac

state=.
lock=script/local/run/agent.sh
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  state="data/profile/${AI_AGENT_PROFILE}"
  lock="${state}/setup.local.toml"
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
running() {
  local project=""
  if [[ -f "${state}/.env.generated" ]]; then
    project="$(sed -n 's/^PROJECT_NAME=//p' "${state}/.env.generated")"
  fi
  [[ -n "${project}" && -n "$(docker ps -q \
    --filter "label=com.docker.compose.project=${project}" \
    --filter "label=com.docker.compose.service=devel")" ]]
}
require_workspace() {
  local mount dir base=() hint='just setup workspace DIR'
  if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
    base=(--base-path "./${state}")
    hint="just setup profile ${AI_AGENT_PROFILE} DIR"
  fi
  mount="$(./script/setup.sh show volumes "${base[@]}" | sed -n 's/^mount_1 = //p' || true)"
  dir="${mount%%:*}"
  if [[ -n "${dir}" && "${dir}" != *WS_PATH* && ! ( "${dir}" == /* && -d "${dir}" ) ]]; then
    echo "just run: the workspace ${dir} is not an existing absolute path; choose one with '${hint}'" >&2
    exit 1
  fi
}
outdated() {
  [[ "${state}/setup.local.toml" -nt "${state}/.env.generated" || setup.toml -nt "${state}/.env.generated" ]] ||
    ! grep -Fqs -- " ${PWD}/${state}/" "${state}/compose.yaml"
}
update_settings() {
  if [[ -z "${AI_AGENT_PROFILE:-}" ]]; then
    if [[ ! -f .env.generated || ! -f compose.yaml ]] || ! ./script/setup.sh check-drift >&2; then ./script/setup.sh apply >&2; fi
  elif outdated; then
    ./script/setup.sh apply --local-conf "${state}/setup.local.toml" -o "${state}" >&2
  fi
}
require_image() {
  local image error
  image="$(sed -n 's/^DOCKER_HUB_USER=//p' "${state}/.env.generated")/$(sed -n 's/^IMAGE_NAME=//p' "${state}/.env.generated"):devel"
  if ! error="$(docker image inspect "${image}" 2>&1 >/dev/null)" && [[ "${error,,}" == *"no such image"* ]]; then
    echo "just run: the image ${image} does not exist; run 'just docker build' first" >&2
    exit 1
  fi
}
start() {
  local status=0
  ./script/hooks/pre/run.sh just-run
  ./script/local/run/host_mounts.sh
  ./script/local/run/compose.sh down >&2
  ./script/local/run/compose.sh up -d devel >&2
  ./script/local/run/gh_login.sh || true
  if grep -Fqs '"/usr/local/bin/docker-data"' "${state}/compose.host.yaml"; then
    if ! ./script/local/run/compose.sh exec -T -u root devel \
      timeout 40 sh -c 'until [ -e /run/ai-agent-docker-ready ]; do sleep 0.1; done' </dev/null; then
      echo "just run: inner Docker failed to start with overlay2; check the directory and rebuild with 'just docker build' if needed" >&2
      ./script/local/run/compose.sh logs --tail 15 devel >&2
      ./script/local/run/compose.sh down >&2
      exit 1
    fi
    return
  fi
  ./script/local/run/compose.sh exec -T -u root devel \
    timeout 5 sh -c 'until [ -e /run/ai_agent-ready ] || [ -e /var/tmp/ai_agent-ready ]; do sleep 0.05; done' </dev/null >/dev/null 2>&1 || status=$?
  if [[ "${status}" == 124 ]]; then
    echo "just run: the container is not ready after 5 seconds; if the image is older than this checkout, run 'just docker build', then '${stop}'" >&2
  fi
}
{
  flock 9
  starting=0
  if ! running; then
    starting=1
    require_workspace
    ./script/local/setup/upgrade.sh
    update_settings
  fi
  if [[ -d "${HOME}/.ai-agent-one-directory" ]]; then
    if ! paths="$(python3 -I script/local/check.py "${HOME%/*}" --refresh)"; then
      printf '%s\n' "${paths}" >&2
      exit 1
    fi
  fi
  if (( starting )); then
    require_image
    start 9<&-
  fi
} 9<"${lock}"
options=()
if [[ ! -t 0 || ! -t 1 ]]; then
  options=(-T)
else
  for variable in TERM COLORTERM; do
    [[ -z "${!variable:-}" ]] || options+=(-e "${variable}")
  done
fi
if [[ -n "${SSH_AUTH_SOCK:-}" ]]; then options+=(-e SSH_AUTH_SOCK); fi
process=()
if [[ "${HERDR_ENV:-}" == 1 ]] && ./script/local/run/enabled.sh herdr; then
  if [[ "$1" == as-host-user && "${2:-}" == bash && "${3:-}" == -c ]]; then
    command_line="${4:-}"
    if [[ "${command_line}" == -- ]]; then command_line="${5:-}"; fi
    cli="$(command_cli "${command_line}")"
  fi
  if [[ -n "${cli}" ]]; then process=(--process-name "${cli}"); fi
  if ./script/local/run/herdr_dir.sh >/dev/null; then
    if ./script/local/run/compose.sh exec -T -u root devel test -S "${HERDR_SOCKET_PATH}" </dev/null >/dev/null 2>&1; then
      for variable in "${!HERDR_@}"; do
        [[ "${variable}" != HERDR_BIN_PATH ]] || variable=HERDR_BIN_PATH=/usr/local/bin/herdr
        options+=(-e "${variable}")
      done
      if [[ -z "${cli}" ]]; then options+=(-e AI_AGENT_HERDR_SHELL=1); fi
    else
      echo "just run: this container was started without this herdr; to use it, run '${stop}', then start again from a herdr pane" >&2
    fi
  fi
fi
exec ./script/local/run/compose.sh "${process[@]}" exec "${options[@]}" devel "$@"
