#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "usage: just setup mount [DIR [TARGET] [ro|rw] | DIR off]; TARGET is an absolute path in the container" >&2
  exit 2
}
mode=rw
args=("$@")
if (( $# > 1 )) && [[ "${!#}" =~ ^(ro|rw|off)$ ]]; then
  mode="${!#}"
  unset 'args[-1]'
fi
count=${#args[@]}
(( count <= 2 )) && [[ "${mode}" != off || "${count}" == 1 ]] || usage
if (( count > 0 )); then
  [[ -n "${args[0]}" && "$*" != *[[:cntrl:]]* ]] || usage
  source="$(realpath -sm -- "${args[0]}")"
  target="${args[1]:-${source}}"
  [[ "${target}" == /* ]] || usage
  target="$(realpath -sm -- "${target}")"
fi

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
state=.
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="data/profile/${AI_AGENT_PROFILE}"
  state="${root}"
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
list="${root}/mounts"
name="$(sed -n 's/^USER_NAME=//p' "${state}/.env.generated" 2>/dev/null || true)"
home="/home/${name:-$(id -un)}"
entries=()
if [[ -e "${list}" ]]; then mapfile -t entries <"${list}"; fi

if (( count == 0 )); then
  if [[ -e "${root}/home" ]]; then echo "${HOME} -> ${home} (rw)"; fi
  for entry in "${entries[@]}"; do
    IFS=$'\t' read -r mode source target <<<"${entry}"
    echo "${source} -> ${target} (${mode})"
  done
  exit 0
fi
if [[ "${mode}" != off ]]; then
  if [[ ! -d "${source}" ]]; then
    echo "setup mount: ${source} is not a directory" >&2
    exit 1
  fi
  if [[ "${home}/" == "${target%/}/"* ]]; then
    echo "setup mount: ${target} holds the container's home; use 'just setup home' to mount the whole home" >&2
    exit 1
  fi
fi

kept=()
for entry in "${entries[@]}"; do
  IFS=$'\t' read -r _ old_source old_target <<<"${entry}"
  if [[ "${old_target}" == "${target}" || ( "${mode}" == off && "${old_source}" == "${source}" ) ]]; then continue; fi
  kept+=("${entry}")
done
if [[ "${mode}" == off ]]; then
  if (( ${#kept[@]} == ${#entries[@]} )); then
    echo "setup mount: ${source} is not in the list; 'just setup mount' shows it" >&2
    exit 1
  fi
  message="${source} is no longer mounted"
else
  kept+=("${mode}"$'\t'"${source}"$'\t'"${target}")
  message="${source} -> ${target} (${mode})"
fi
mkdir -p "${root}"
if (( ${#kept[@]} > 0 )); then printf '%s\n' "${kept[@]}" | LC_ALL=C sort -t $'\t' -k 3 >"${list}"; else : >"${list}"; fi
echo "setup mount: ${message}. A running container keeps the old mounts until you run '${stop}'."
