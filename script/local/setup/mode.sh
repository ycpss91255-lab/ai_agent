#!/usr/bin/env bash
set -euo pipefail

mode="${1:-}"
options=("${@:2}")
valid=1
[[ "${mode}" == host || ( "${mode}" == container && ${#options[@]} == 0 ) ]] || valid=0
for option in "${options[@]}"; do [[ "${option}" =~ ^no-(network|docker)$ ]] || valid=0; done
if (( ! valid )); then
  echo "usage: just setup mode host [no-network] [no-docker] | container" >&2
  exit 2
fi
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
conf=setup.local.toml
base=()
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="data/profile/${AI_AGENT_PROFILE}"
  conf="${root}/setup.local.toml"
  base=(--base-path "./${root}")
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
file="${root}/mode"
saved() { sed -n "s/^$1=//p" "${file}"; }
set_up() { "./script/local/setup/$1.sh" "${@:2}" >/dev/null; }
change() { ./script/setup.sh "$1" "${base[@]}" --local "${@:2}" >/dev/null; }
mounts() { ./script/setup.sh show volumes "${base[@]}" | sed -n 's/^mount_[0-9]* = //p'; }
env_90() { ./script/setup.sh show environment "${base[@]}" | sed -n 's/^env_90 = //p'; }
own_mounts() { grep -Eqs '^[[:space:]]*\[\[[[:space:]]*volumes[[:space:]]*\]\]' "${conf}"; }
restore() {
  local old=() now=() want=() i mount target value
  mapfile -t old < <(saved mount)
  mapfile -t now < <(mounts)
  for i in "${!now[@]}"; do
    want[i]="${now[i]}"
    target="${now[i]#*:}"
    target="${target%%:*}"
    case "${target}" in
      */.claude | */.codex | */.gemini | */.agents | */.config/gh | /run/host-claude)
        for mount in "${old[@]}" "${old[i]:-}"; do
          if [[ "${mount#*:}:" == "${target}:"* ]]; then want[i]="${mount}"; fi
        done
        ;;
    esac
  done
  if [[ "$(saved own_mounts)" == no && "${want[*]}" == "${old[*]}" ]]; then
    if own_mounts; then
      awk '
        /^\[\[volumes\]\]$/ { blank = ""; inside = 1; next }
        /^$/ { blank = blank "\n"; next }
        inside && !/^[[#]/ { next }
        { printf "%s", blank; blank = ""; inside = 0; print }
      ' "${conf}" >"${conf}.new"
      cat "${conf}.new" >"${conf}"
      rm -- "${conf}.new"
    fi
  else
    for i in "${!now[@]}"; do
      [[ "${want[i]}" == "${now[i]}" ]] || change set "volumes.mount_$((i + 1))" "${want[i]}"
    done
  fi
  value="$(env_90)"
  mount="$(saved env_90)"
  if [[ -n "${mount}" && -z "${value}" ]]; then
    change set environment.env_90 "${mount}"
  elif [[ -z "${mount}" && "${value}" == 'CLAUDE_CONFIG_DIR=/home/${USER_NAME}/.claude' ]]; then
    change remove environment.env_90
  fi
  if [[ "$(saved conf)" == no && -e "${conf}" ]] && ! grep -Eq '^[[:space:]]*[^#[:space:]]' "${conf}"; then rm -- "${conf}"; fi
  if [[ -n "$(saved login)" ]]; then
    mkdir -p "${root}/login"
    saved login | xargs -n 1 >"${root}/login/enabled"
  else
    rm -f "${root}/login/enabled"
  fi
  set_up home "$(saved home)"
  [[ -n "${AI_AGENT_PROFILE:-}" ]] || ./script/setup.sh apply >/dev/null
  rm -f "${file}"
}

if [[ "${mode}" == container ]]; then
  if [[ -e "${file}" ]]; then restore; fi
  message="its own network and Docker again, with the settings from before 'mode host'"
else
  if [[ ! -e "${file}" ]]; then
    ./script/local/setup/upgrade.sh
    mkdir -p "${root}"
    {
      echo "herdr=on"
      echo "sessions=on"
      echo "home=$([[ -e "${root}/home" ]] && echo on || echo off)"
      echo "login=$(cat "${root}/login/enabled" 2>/dev/null | xargs)"
      echo "conf=$([[ -e "${conf}" ]] && echo yes || echo no)"
      echo "own_mounts=$(own_mounts && echo yes || echo no)"
      echo "env_90=$(env_90)"
      mounts | sed 's/^/mount=/'
    } >"${file}.new"
    mv -- "${file}.new" "${file}"
    trap 'restore || rm -f "${file}"' EXIT
    set_up home on
    if [[ -z "$(saved login)" ]]; then set_up memory login; fi
    trap - EXIT
  fi
  sed -i '/^options=/d' "${file}"
  echo "options=${options[*]}" >>"${file}"
  message="the agents use this host as you do, except for separate logins. They can read and change every file in ${HOME}"
  access='amounts to root on the host'
  if [[ "$(docker info --format '{{.SecurityOptions}}')" == *name=rootless* ]]; then
    access='can do what you can on the host'
    proc="${PROC_DIR:-/proc}"
    socket="$(docker context inspect --format '{{.Endpoints.docker.Host}}')"
    pid="$(cat "$(dirname "${socket#unix://}")/docker.pid" 2>/dev/null || true)"
    theirs="$(readlink "${proc}/${pid:-none}/ns/net" || true)"
    if [[ " ${options[*]} " != *" no-network "* && -n "${theirs}" && "${theirs}" != "$(readlink "${proc}/self/ns/net")" ]]; then
      network=". This rootless Docker has a network of its own, so services on the host's 127.0.0.1 are out of reach"
    fi
  fi
  [[ " ${options[*]} " == *" no-docker "* ]] || message+=", and control the host's Docker, which ${access}"
  message+="${network:-}"
fi
echo "setup mode: ${mode}; ${message}. A running container keeps the old mode until you run '${stop}'."
