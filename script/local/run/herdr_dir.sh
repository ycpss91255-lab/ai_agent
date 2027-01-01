#!/usr/bin/env bash
set -euo pipefail

dir="$(dirname "${HERDR_SOCKET_PATH:-/}")"
real="$(realpath -m -- "${dir}")"
if [[ "$(realpath -m -- "${HOME}")/" == "${real%/}/"* || "${real}" -ef /tmp || "${real}" -ef "${XDG_RUNTIME_DIR:-/tmp}" ]]; then
  echo "just run: herdr is not available in the container: HERDR_SOCKET_PATH is directly in ${dir}, which holds more than herdr" >&2
  exit 1
fi
printf '%s\n' "${dir}"
