#!/usr/bin/env bash
set -euo pipefail

dir="${1:?usage: just setup workspace DIR}"
dir="$(cd -P -- "${dir}" && pwd)"
if [[ "${dir}" == *[[:space:]:]* ]]; then
  echo "setup workspace: paths with spaces or colons are not supported: ${dir}" >&2
  exit 1
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
target=()
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  target=(--base-path "./data/profile/${AI_AGENT_PROFILE}")
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
mapfile -t mounts < <(./script/setup.sh show volumes "${target[@]}" | sed -n 's/^mount_[0-9]* = //p')
if (( ${#mounts[@]} == 0 )); then
  echo "setup workspace: no mounts found in setup.toml" >&2
  exit 1
fi
mounts[0]="${dir}:/home/\${USER_NAME}/work"
for i in "${!mounts[@]}"; do
  ./script/setup.sh set "${target[@]}" --local "volumes.mount_$((i + 1))" "${mounts[i]}"
done
echo "setup workspace: ${dir}. A running container keeps the old directory until you run '${stop}'."
