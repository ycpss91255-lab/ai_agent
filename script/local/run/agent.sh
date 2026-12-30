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
{
  flock 9
  running || ./script/run.sh -d >&2 9<&-
} 9<script/local/run/agent.sh
tty=()
if [[ ! -t 0 || ! -t 1 ]]; then tty=(-T); fi
exec ./script/exec.sh "${tty[@]}" -- "$@"
