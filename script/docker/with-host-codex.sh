#!/usr/bin/env bash
set -euo pipefail

exec unshare --user --map-root-user --mount -- \
  sh -c 'mount --bind /run/host-home/.codex "${HOME}/.codex" && ids="$1 $2" && shift 2 && exec unshare --user --map-user="${ids% *}" --map-group="${ids#* }" -- /usr/local/bin/codex "$@"' \
  sh "$(id -u)" "$(id -g)" "$@"
