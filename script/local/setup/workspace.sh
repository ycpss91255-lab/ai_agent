#!/usr/bin/env bash
set -euo pipefail

dir="${1:?usage: just setup workspace DIR}"
dir="$(cd -P -- "${dir}" && pwd)"
if [[ "${dir}" == *[[:space:]:]* ]]; then
  echo "setup workspace: paths with spaces or colons are not supported: ${dir}" >&2
  exit 1
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
mapfile -t mounts < <(./script/setup.sh show volumes | sed -n 's/^mount_[0-9]* = //p')
if (( ${#mounts[@]} == 0 )); then
  echo "setup workspace: no mounts found in setup.toml" >&2
  exit 1
fi
mounts[0]="${dir}:/home/\${USER_NAME}/work"
for i in "${!mounts[@]}"; do
  ./script/setup.sh set --local "volumes.mount_$((i + 1))" "${mounts[i]}"
done
echo "setup workspace: ${dir}. A running container keeps the old directory until you run 'just docker stop'."
