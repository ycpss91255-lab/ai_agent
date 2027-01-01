#!/usr/bin/env bash
set -euo pipefail

name="$1"
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then root="data/profile/${AI_AGENT_PROFILE}"; fi
value=""
if [[ -e "${root}/mode" ]]; then
  value="$(sed -n "s/^${name}=//p" "${root}/mode")"
elif [[ -e "${root}/${name}" ]]; then
  value="$(<"${root}/${name}")"
  value="${value:-on}"
elif [[ -e "data/${name}" ]]; then
  value=on
fi
[[ "${value}" == on ]]
