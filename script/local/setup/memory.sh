#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
if [[ "${mode}" != shared && "${mode}" != separate ]]; then
  echo "usage: just setup memory shared|separate" >&2
  exit 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
home='/home/${USER_NAME}'
declare -A source=(
  ["${home}/.claude"]='${HOME}/.claude'
  ["${home}/.codex"]='${HOME}/.codex'
  ["${home}/.gemini"]='${HOME}/.gemini'
  ["${home}/.agents"]='${HOME}/.agents'
  [/run/host-claude]='./data/host-claude'
)
if [[ "${mode}" == separate ]]; then
  for target in "${!source[@]}"; do
    name="${target##*/}"
    source["${target}"]="./data/memory/${name#.}"
  done
fi

mapfile -t mounts < <(./script/setup.sh show volumes | sed -n 's/^mount_[0-9]* = //p')
declare -A found=()
for i in "${!mounts[@]}"; do
  rest="${mounts[i]#*:}"
  target="${rest%%:*}"
  [[ -n "${source["${target}"]:-}" ]] || continue
  mounts[i]="${source["${target}"]}:${rest}"
  found["${target}"]=1
done
for target in "${!source[@]}"; do
  if [[ -z "${found["${target}"]:-}" ]]; then
    echo "setup memory: no mount for ${target}; restore it from setup.toml first" >&2
    exit 1
  fi
done

if [[ "${mode}" == separate ]]; then
  mkdir -p data/memory/{claude,codex,gemini,agents,host-claude}
  chmod 0700 data/memory
fi
for i in "${!mounts[@]}"; do
  ./script/setup.sh set --local "volumes.mount_$((i + 1))" "${mounts[i]}"
done
if [[ "${mode}" == separate ]]; then
  ./script/setup.sh set --local environment.env_90 "CLAUDE_CONFIG_DIR=${home}/.claude"
elif [[ "$(./script/setup.sh show environment)" == *'env_90 = CLAUDE_CONFIG_DIR='* ]]; then
  ./script/setup.sh remove --local environment.env_90
fi
./script/setup.sh apply
echo "setup memory: ${mode}. A running container keeps the old setting until you run 'just docker stop'."
