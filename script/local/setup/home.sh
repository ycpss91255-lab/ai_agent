#!/usr/bin/env bash
set -euo pipefail

mode="${1:-on}"
if [[ ! "${mode}" =~ ^(on|off)$ || $# -gt 1 ]]; then
  echo "usage: just setup home [on|off]" >&2
  exit 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="data/profile/${AI_AGENT_PROFILE}"
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
if [[ "${mode}" == off ]]; then
  rm -f "${root:?}/home"
  message="${HOME} is no longer mounted"
else
  version="$(docker compose version --short)"
  if [[ "$(printf '%s\n' 2.24.4 "${version#v}" | sort -V | head -n 1)" != 2.24.4 ]]; then
    echo "setup home: needs Docker Compose 2.24.4 or newer; this is ${version}" >&2
    exit 1
  fi
  mkdir -p "${root}"
  touch "${root}/home"
  message="the agents can read and change every file in ${HOME}, including keys and passwords"
fi
echo "setup home: ${message}. A running container keeps the old mounts until you run '${stop}'."
