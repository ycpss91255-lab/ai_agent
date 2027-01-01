#!/usr/bin/env bash
set -euo pipefail

root=./data
conf=setup.local.toml
base=()
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  conf="${root}/setup.local.toml"
  base=(--base-path "${root}")
fi
show() { ./script/setup.sh show volumes "$@" | sed -n 's/^mount_[0-9]* = //p'; }
if ! grep -Eqs '^[[:space:]]*\[\[[[:space:]]*volumes[[:space:]]*\]\]' "${conf}"; then
  if [[ "${1:-}" == list ]]; then show "${base[@]}"; fi
  exit 0
fi

current="$(show "${base[@]}")"
[[ -n "${current}" ]] || exit 1
mapfile -t mounts <<<"${current}"
source ./script/local/setup/mount_paths.sh
mount_home="$(container_home)"
declare -A added=(["${mount_home}/.config/gh"]=1) seen=()
custom=0
separate=0
inspect_mount() {
  local target="$1" path="$2" name="${1##*/}"
  seen["${target}"]=1
  case "${target}" in
    "${mount_home}"/.claude | "${mount_home}"/.codex | "${mount_home}"/.gemini | "${mount_home}"/.agents)
      case "$(mount_path "${path}")" in
        "${root}/memory/${name#.}" | "./data/memory/${name#.}") separate=1 ;;
        "${HOME}/${name}") ;;
        *) custom=1 ;;
      esac ;;
    /run/host-claude)
      if [[ "${path}" == "${root}/memory/host-claude" || "${path}" == ./data/memory/host-claude ]]; then separate=1; fi ;;
  esac
}
for mount in "${mounts[@]}"; do
  rest="${mount#*:}"
  target="$(mount_path "${rest%%:*}")"
  if [[ -n "${seen["${target}"]:-}" ]]; then
    echo "setup: duplicate mount target ${target} in ${conf}" >&2
    exit 1
  fi
  inspect_mount "${target}" "${mount%%:*}"
done
if [[ -f "${root}/mounts" ]]; then
  while IFS=$'\t' read -r _ path target; do
    inspect_mount "$(mount_path "${target}")" "${path}"
  done <"${root}/mounts"
fi
dir="$(mktemp -d)"
trap 'rm -f -- "${dir}/setup.toml"; rmdir -- "${dir}"' EXIT
ln -s "${PWD}/setup.toml" "${dir}/setup.toml"
defaults="$(show --base-path "${dir}")"
while IFS= read -r mount; do
  [[ -n "${mount}" ]] || continue
  rest="${mount#*:}"
  target="${rest%%:*}"
  key="$(mount_path "${target}")"
  [[ -n "${added["${key}"]:-}" ]] || continue
  if [[ -n "${seen["${key}"]:-}" ]] || grep -Fxq "# omit-mount ${target}" "${conf}"; then continue; fi
  if (( custom )); then
    command="just setup"
    if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then command="just in ${AI_AGENT_PROFILE}"; fi
    echo "setup: custom memory, skipping ${key}. To share the host login, run '${command} mount ~/.config/gh ${key}'." >&2
    continue
  fi
  source="${mount%%:*}"
  if [[ "${source}" == ./data/host-claude ]]; then source="${root}/host-claude"; fi
  if [[ "${separate}" == 1 && ( "${source}" == '${HOME}/'* || "${target}" == /run/host-claude ) ]]; then
    name="${target##*/}"
    source="${root}/memory/${name#.}"
    (umask 077 && mkdir -p "${source}")
  fi
  mounts+=("${source}:${rest}")
  if [[ "${1:-}" != list ]]; then
    ./script/setup.sh set "${base[@]}" --local "volumes.mount_${#mounts[@]}" "${source}:${rest}" >/dev/null
  fi
  echo "setup: adding default mount ${target}. To remove it, delete its [[volumes]] entry and add '# omit-mount ${target}' in ${conf}." >&2
done <<<"${defaults}"
if [[ "${1:-}" == list ]]; then printf '%s\n' "${mounts[@]}"; fi
