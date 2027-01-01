#!/usr/bin/env bash
set -euo pipefail

fail() { echo "docker-data: $*" >&2; exit 1; }
repo="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
root="${repo}/data"
state="${repo}"
name=ai-agent-default
stop='just docker stop'
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="${root}/profile/${AI_AGENT_PROFILE}"
  state="${root}"
  name="ai-agent-profile-${AI_AGENT_PROFILE}"
  stop="just in ${AI_AGENT_PROFILE} stop"
fi
file="${root}/docker-data"
case "$#:${1:-}" in
  0:) if [[ -f "${file}" ]]; then cat "${file}"; else echo off; fi; exit ;;
  1:off) rm -f -- "${file}" ;;
  1:clean | 1:) fail "expected DIR, off or clean DIR" ;;
  1:* | 2:clean)
    parent="$(realpath -e -- "${!#}")"
    [[ -d "${parent}" && "${parent}" != *[[:cntrl:],]* ]] || fail "choose an existing directory without commas or control characters"
    dir="${parent%/}/${name}"
    if [[ "$1" == clean ]]; then
      [[ -f "${file}" && "$(<"${file}")" == "${dir}" && ! -L "${dir}" ]] || fail "select ${dir} first"
      env_file="${state}/.env.generated"
      image="$(sed -n 's/^DOCKER_HUB_USER=//p' "${env_file}")/$(sed -n 's/^IMAGE_NAME=//p' "${env_file}"):devel"
      docker run --rm --pull never --network none --user root --entrypoint /usr/local/bin/docker-data \
        --mount "type=bind,src=${dir},dst=/var/lib/docker,bind-recursive=disabled" "${image}" clean "${name}"
      exit
    fi
    if mkdir -m 0700 -- "${dir}" 2>/dev/null; then
      printf '%s\n' "${name}" >"${dir}/.ai-agent-docker"
    elif [[ ! -d "${dir}" || -L "${dir}" || ( -x "${dir}" && ! -f "${dir}/.ai-agent-docker" ) ]]; then
      fail "${dir} is not a managed directory"
    fi
    mkdir -p "${root}"
    printf '%s\n' "${dir}" >"${file}.$$"
    mv -fT "${file}.$$" "${file}"
    echo "docker-data: ${dir}"
    ;;
  *) fail "expected DIR, off or clean DIR" ;;
esac
echo "docker-data: run '${stop}' to apply the change. Existing data is kept."
