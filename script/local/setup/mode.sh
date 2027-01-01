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
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="data/profile/${AI_AGENT_PROFILE}"
  conf="${root}/setup.local.toml"
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
file="${root}/mode"
saved() { sed -n "s/^$1=//p" "${file}"; }
set_up() { "./script/local/setup/$1.sh" "${@:2}" >/dev/null; }
restore() {
  local settings
  read -ra settings <<<"$(saved memory)"
  set_up home "$(saved home)"
  set_up herdr "$(saved herdr)"
  set_up sessions "$(saved sessions)"
  set_up memory "${settings[@]}"
  rm -f "${file}"
}

if [[ "${mode}" == container ]]; then
  if [[ -e "${file}" ]]; then restore; fi
  message="its own network and Docker again, with the settings from before 'mode host'"
else
  if [[ ! -e "${file}" ]]; then
    memory=shared
    if grep -Fqs "\"./${root}/memory/host-claude\"" "${conf}"; then
      memory=separate
    elif [[ -s "${root}/login/enabled" ]]; then
      memory="login $(xargs <"${root}/login/enabled")"
    fi
    mkdir -p "${root}"
    {
      echo "memory=${memory}"
      for name in home herdr sessions; do
        echo "${name}=$([[ -e "${root}/${name}" ]] && echo on || echo off)"
      done
    } >"${file}"
    trap 'restore || true' EXIT
    set_up home on
    set_up herdr on
    set_up sessions on
    if [[ "${memory}" != login* ]]; then set_up memory login; fi
    trap - EXIT
  fi
  sed -i '/^options=/d' "${file}"
  echo "options=${options[*]}" >>"${file}"
  message="the agents use this host as you do, except for separate logins. They can read and change every file in ${HOME}"
  access='amounts to root on the host'
  if [[ "$(docker info --format '{{.SecurityOptions}}')" == *name=rootless* ]]; then
    access='can do what you can on the host'
    [[ " ${options[*]} " == *" no-network "* ]] || network=". Under rootless Docker, the network is that of Docker, not of the host: services on the host's 127.0.0.1 are out of reach"
  fi
  [[ " ${options[*]} " == *" no-docker "* ]] || message+=", and control the host's Docker, which ${access}"
  message+="${network:-}"
fi
echo "setup mode: ${mode}; ${message}. A running container keeps the old mode until you run '${stop}'."
