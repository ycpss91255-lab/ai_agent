#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../../.."
running() {
  local project=""
  if [[ -f .env.generated ]]; then
    project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
  fi
  [[ -n "${project}" && -n "$(docker ps -q \
    --filter "label=com.docker.compose.project=${project}" \
    --filter "label=com.docker.compose.service=devel")" ]]
}
require_image() {
  local image error
  [[ -f .env.generated ]] || ./script/setup.sh apply >&2
  image="$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
  if ! error="$(docker image inspect "${image}" 2>&1 >/dev/null)" && [[ "${error,,}" == *"no such image"* ]]; then
    echo "just run: the image ${image} does not exist; run 'just docker build' first" >&2
    exit 1
  fi
}
{
  flock 9
  running || require_image
  running || ./script/run.sh -d >&2 9<&-
} 9<script/local/run/agent.sh
tty=()
if [[ ! -t 0 || ! -t 1 ]]; then tty=(-T); fi
exec ./script/exec.sh "${tty[@]}" -- "$@"
