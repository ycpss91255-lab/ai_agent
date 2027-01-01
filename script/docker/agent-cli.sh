#!/usr/bin/env bash
set -euo pipefail
cli="$(basename "$0")"
if [[ "${cli}" == codex && "${1:-}" =~ ^(archive|unarchive)$ && -d "${HOST_HOME:-/run/host-home}/.codex" ]]; then
  exec as-host-user with-host-codex "$@"
fi
exec as-host-user "/usr/local/bin/${cli}" "$@"
