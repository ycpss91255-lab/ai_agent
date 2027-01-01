#!/usr/bin/env bash
set -euo pipefail

name=docker
if [[ "${1:-}" == --process-name ]]; then
  name="$2"
  shift 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then state="data/profile/${AI_AGENT_PROFILE}"; fi
set -a
# shellcheck source=/dev/null
source "${state}/.env.generated"
set +a
files=(-f "${state}/compose.yaml")
if [[ "${1:-}" == --base-only ]]; then
  shift
elif [[ "${1:-}" == --preview ]]; then
  shift
  files+=(-f -)
elif [[ -e "${state}/compose.host.yaml" ]]; then
  files+=(-f "${state}/compose.host.yaml")
fi
exec -a "${name}" docker compose -p "${PROJECT_NAME}" "${files[@]}" --env-file "${state}/.env.generated" "$@"
