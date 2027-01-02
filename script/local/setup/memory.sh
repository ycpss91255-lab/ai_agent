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
source ./script/local/setup/mount_paths.sh
mount_home="$(container_home)"
root=./data
base=()
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  base=(--base-path "${root}")
fi
declare -A source=(
  ["${mount_home}/.claude"]='${HOME}/.claude'
  ["${mount_home}/.codex"]='${HOME}/.codex'
  ["${mount_home}/.gemini"]='${HOME}/.gemini'
  ["${mount_home}/.agents"]='${HOME}/.agents'
  ["${mount_home}/.config/gh"]='${HOME}/.config/gh'
  [/run/host-claude]="${root}/host-claude"
)
current="$(./script/local/setup/upgrade.sh list)"
mapfile -t mounts <<<"${current}"
declare -A found=()
for i in "${!mounts[@]}"; do
  rest="${mounts[i]#*:}"
  target="$(mount_path "${rest%%:*}")"
  [[ -n "${source["${target}"]:-}" ]] || continue
  found["${target}"]=1
  name="${target##*/}"
  shared="${source["${target}"]}"
  private="${root}/memory/${name#.}"
  case "$(mount_path "${mounts[i]%%:*}")" in
    "$(mount_path "${shared}")" | "${private}" | "./data/memory/${name#.}" | ./data/host-claude) ;;
    *)
      if [[ "${mode}" == separate ]]; then
        echo "setup memory: warning: ${target} is not separated (custom source: ${mounts[i]%%:*})" >&2
      fi
      continue ;;
  esac
  if [[ "${mode}" == separate ]]; then
    mounts[i]="${private}:${rest}"
  else
    mounts[i]="${shared}:${rest}"
  fi
done
if [[ "${mode}" == separate && -f "${root}/mounts" ]]; then
  while IFS=$'\t' read -r _ path target; do
    target="$(mount_path "${target}")"
    for dir in "${!source[@]}"; do
      if [[ "${target}/" == "${dir}/"* ]]; then
        echo "setup memory: warning: ${target} is not separated (extra mount: ${path})" >&2
        break
      fi
    done
  done <"${root}/mounts"
fi
for target in "${!source[@]}"; do
  if [[ "${target}" != "${mount_home}/.config/gh" && -z "${found["${target}"]:-}" ]]; then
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
