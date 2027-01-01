#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then state="data/profile/${AI_AGENT_PROFILE}"; fi
set -a
# shellcheck source=/dev/null
source "${state}/.env.generated"
set +a
files=(-f "${state}/compose.yaml")
if [[ -e "${state}/compose.host.yaml" ]]; then files+=(-f "${state}/compose.host.yaml"); fi
exec -a "${PROCESS_NAME:-docker}" docker compose -p "${PROJECT_NAME}" "${files[@]}" --env-file "${state}/.env.generated" "$@"
