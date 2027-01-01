#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state=.
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then state="data/profile/${AI_AGENT_PROFILE}"; fi
set -a
# shellcheck source=/dev/null
source "${state}/.env.generated"
set +a
exec docker compose -p "${PROJECT_NAME}" -f "${state}/compose.yaml" --env-file "${state}/.env.generated" "$@"
