#!/usr/bin/env bash

one_directory() {
  local root path resolved repo
  if [[ $# != 1 || ! -d "$1" ]]; then
    echo 'usage: source script/local/one-directory.sh DIR' >&2
    return 2
  fi
  root="$(realpath -e -- "$1")" || return 1
  if [[ "${root}" == / || "${root}" == *[[:space:]:]* ]]; then
    echo "choose a private directory without spaces or colons: ${root}" >&2
    return 1
  fi
  repo="$(cd -P -- "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || return 1
  if [[ "${repo}" != "${root}/"* ]]; then
    echo "outside checkout: ${repo}" >&2
    return 1
  fi
  for path in home home/.local/bin/just home/.docker/buildx home/.config home/.cache home/.local/share home/.local/state tmp run; do
    resolved="$(realpath -m -- "${root}/${path}")" || return 1
    if [[ "${resolved}" != "${root}/"* ]]; then
      echo "outside: ${root}/${path} -> ${resolved}" >&2
      return 1
    fi
  done
  (umask 077 && mkdir -p -- "${root}"/{home/.local/bin,home/.ai-agent-one-directory,tmp,run}) || return 1
  export HOME="${root}/home" TMPDIR="${root}/tmp" XDG_RUNTIME_DIR="${root}/run"
  export TMP="${TMPDIR}" TEMP="${TMPDIR}" JUST_TEMPDIR="${TMPDIR}"
  export DOCKER_CONFIG="${HOME}/.docker" BUILDX_CONFIG="${HOME}/.docker/buildx"
  export XDG_CONFIG_HOME="${HOME}/.config" XDG_CACHE_HOME="${HOME}/.cache"
  export XDG_DATA_HOME="${HOME}/.local/share" XDG_STATE_HOME="${HOME}/.local/state"
  export PATH="${HOME}/.local/bin:${PATH}"
  unset SSH_AUTH_SOCK HERDR_ENV HISTFILE
}

one_directory "$@"
