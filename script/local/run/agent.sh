#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../../.."
project=""
if [[ -f .env.generated ]]; then
  project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
fi
if [[ -z "${project}" || -z "$(docker ps -q \
  --filter "label=com.docker.compose.project=${project}" \
  --filter "label=com.docker.compose.service=devel")" ]]; then
  ./script/run.sh -d >&2
fi
tty=()
if [[ ! -t 0 || ! -t 1 ]]; then tty=(-T); fi
exec ./script/exec.sh "${tty[@]}" -- "$@"
