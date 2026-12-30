#!/usr/bin/env bash
set -euo pipefail

read -r _ host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}"
if [[ "${EUID}" == 0 || "${host_uid}" == 0 || -n "${AS_HOST_USER:-}" ]]; then
  exec "$@"
fi
if [[ -O "${HOME}" ]]; then
  sudo find "${HOME}" -xdev -user "$(id -u)" -exec chown -h 0:0 {} +
fi
exec sudo -E unshare --user --map-user="$(id -u)" --map-group="$(id -g)" -- \
  env AS_HOST_USER=1 HOME="${HOME}" USER="$(id -un)" LOGNAME="$(id -un)" PATH="${PATH}" "$@"
