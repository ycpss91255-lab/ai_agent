#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
lock=script/local/run/agent.sh
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  state="data/profile/${AI_AGENT_PROFILE}"
  lock="${state}/setup.local.toml"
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
  local mount dir
  [[ -n "${AI_AGENT_PROFILE:-}" ]] || return 0
  mount="$(./script/setup.sh show volumes --base-path "./${state}" | sed -n 's/^mount_1 = //p' || true)"
  dir="${mount%%:*}"
  if [[ -n "${dir}" && "${dir}" != *WS_PATH* && ! ( "${dir}" == /* && -d "${dir}" ) ]]; then
    echo "just in: the workspace ${dir} is not an existing absolute path; choose one with 'just setup profile ${AI_AGENT_PROFILE} DIR'" >&2
    exit 1
  fi
}
outdated() {
  [[ "${state}/setup.local.toml" -nt "${state}/.env.generated" || setup.toml -nt "${state}/.env.generated" ]] ||
    ! grep -Fqs -- " ${PWD}/${state}/" "${state}/compose.yaml"
}
update_settings() {
  if [[ -z "${AI_AGENT_PROFILE:-}" ]]; then
    [[ -f .env.generated ]] || ./script/setup.sh apply >&2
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
  if [[ -z "${AI_AGENT_PROFILE:-}" ]]; then
    ./script/run.sh -d >&2
    return
  fi
  ./script/hooks/pre/run.sh
  ./script/local/run/compose.sh down >&2
  ./script/local/run/compose.sh up -d devel >&2
}
{
  flock 9
  if ! running; then
    require_workspace
    update_settings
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
exec ./script/local/run/compose.sh exec "${options[@]}" devel "$@"
