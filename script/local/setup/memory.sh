#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
clis=("${@:2}")
if [[ "${mode}" == login && ${#clis[@]} == 0 ]]; then clis=(claude codex agy); fi
valid=1
[[ "${mode}" =~ ^(shared|separate|login)$ && ( "${mode}" == login || ${#clis[@]} == 0 ) ]] || valid=0
for cli in "${clis[@]}"; do [[ "${cli}" =~ ^(claude|codex|agy)$ ]] || valid=0; done
if (( ! valid )); then
  echo "usage: just setup memory shared|separate|login [claude|codex|agy ...]" >&2
  exit 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
home='/home/${USER_NAME}'
root=./data
base=()
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  base=(--base-path "${root}")
fi
declare -A source=(
  ["${home}/.claude"]='${HOME}/.claude'
  ["${home}/.codex"]='${HOME}/.codex'
  ["${home}/.gemini"]='${HOME}/.gemini'
  ["${home}/.agents"]='${HOME}/.agents'
  ["${home}/.config/gh"]='${HOME}/.config/gh'
  [/run/host-claude]="${root}/host-claude"
)
if [[ "${mode}" == separate ]]; then
  for target in "${!source[@]}"; do
    name="${target##*/}"
    source["${target}"]="${root}/memory/${name#.}"
  done
fi

mapfile -t mounts < <(./script/setup.sh show volumes "${base[@]}" | sed -n 's/^mount_[0-9]* = //p')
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
    echo "setup memory: no mount for ${target}; copy its [[volumes]] entry from setup.toml to setup.local.toml first" >&2
    exit 1
  fi
done

config_dir="CLAUDE_CONFIG_DIR=${home}/.claude"
env_90="$(./script/setup.sh show environment "${base[@]}" | sed -n 's/^env_90 = //p')"
if [[ "${mode}" == separate && -n "${env_90}" && "${env_90}" != "${config_dir}" ]]; then
  echo "setup memory: environment.env_90 is already used (${env_90%%=*}); move it to another number in setup.local.toml first" >&2
  exit 1
fi

if [[ "${mode}" == separate ]]; then
  mkdir -p "${root}"/memory/{claude,codex,gemini,agents,gh,host-claude}
  chmod 0700 "${root}/memory"
fi
for i in "${!mounts[@]}"; do
  ./script/setup.sh set "${base[@]}" --local "volumes.mount_$((i + 1))" "${mounts[i]}"
done
if [[ "${mode}" == separate ]]; then
  ./script/setup.sh set "${base[@]}" --local environment.env_90 "${config_dir}"
  rm -f "${root}/host-claude/claude.json" "${root}/host-claude/gitconfig"
elif [[ "${env_90}" == "${config_dir}" ]]; then
  ./script/setup.sh remove "${base[@]}" --local environment.env_90
fi
if [[ "${mode}" == login ]]; then
  mkdir -p "${root}/login"
  chmod 0700 "${root}/login"
  printf '%s\n' "${clis[@]}" | sort -u >"${root}/login/enabled"
else
  rm -f "${root}/login/enabled"
fi
[[ -z "${AI_AGENT_PROFILE:-}" ]] || exit 0
./script/setup.sh apply
echo "setup memory: ${mode}. A running container keeps the old setting until you run 'just docker stop'."
