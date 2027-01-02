#!/usr/bin/env bash
set -euo pipefail
cli="$(basename "$0")"
if [[ "${cli}" == codex && "${1:-}" =~ ^(archive|unarchive)$ && -d "${HOST_HOME:-/run/host-home}/.codex" ]]; then
  exec as-host-user with-host-codex "$@"
fi
if [[ "${AI_AGENT_HERDR_SHELL:-}" == 1 && "${HERDR_ENV:-}" == 1 && -n "${HERDR_PANE_ID:-}" && -n "${HERDR_SOCKET_PATH:-}" ]]; then
  exec as-host-user herdr-run "/usr/local/bin/${cli}" "$@"
fi
exec as-host-user "/usr/local/bin/${cli}" "$@"
