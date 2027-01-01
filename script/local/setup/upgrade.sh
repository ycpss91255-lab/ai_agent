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
declare -A seen=()
separate=0
for mount in "${mounts[@]}"; do
  rest="${mount#*:}"
  target="${rest%%:*}"
  if [[ -n "${seen["${target}"]:-}" ]]; then
    echo "setup: duplicate mount target ${target} in ${conf}" >&2
    exit 1
  fi
  seen["${target}"]=1
  case "${target}" in
    '/home/${USER_NAME}/.'* | /run/host-claude)
      name="${target##*/}"
      if [[ "${mount%%:*}" == "${root}/memory/${name#.}" ]]; then separate=1; fi
      ;;
  esac
done
dir="$(mktemp -d)"
trap 'rm -f -- "${dir}/setup.toml"; rmdir -- "${dir}"' EXIT
ln -s "${PWD}/setup.toml" "${dir}/setup.toml"
defaults="$(show --base-path "${dir}")"
while IFS= read -r mount; do
  [[ -n "${mount}" ]] || continue
  rest="${mount#*:}"
  target="${rest%%:*}"
  if [[ -n "${seen["${target}"]:-}" ]] || grep -Fxq "# omit-mount ${target}" "${conf}"; then continue; fi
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
