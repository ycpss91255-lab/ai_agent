#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../../.."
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
update_settings() {
  if [[ -z "${AI_AGENT_PROFILE:-}" ]]; then
    [[ -f .env.generated ]] || ./script/setup.sh apply >&2
  elif [[ ! "${state}/.env.generated" -nt "${state}/setup.local.toml" || ! "${state}/.env.generated" -nt setup.toml ]]; then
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
