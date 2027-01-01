#!/usr/bin/env bash
set -euo pipefail

name="$1"
value="${2:-}"
if [[ ! "${value}" =~ ^(on|off)$ ]]; then
  echo "usage: just setup ${name} on|off" >&2
  exit 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
stop="'just docker stop', or 'just in NAME stop' for a profile"
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="data/profile/${AI_AGENT_PROFILE}"
  stop="'just in ${AI_AGENT_PROFILE} stop'"
fi
if [[ -e "${root}/mode" ]]; then
  sed -i "s/^${name}=.*/${name}=${value}/" "${root}/mode"
elif [[ "${value}" == on ]]; then
  mkdir -p "${root}"
  : >"${root}/${name}"
elif [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  echo off >"${root}/${name}"
else
  rm -f "${root}/${name}"
fi
echo "setup ${name}: ${value}. A running container keeps the old setting until you run ${stop}."
