#!/usr/bin/env bash
set -euo pipefail

host="${HOST_HOME:-/run/host-home}/.codex"
hidden=()
for file in auth.json .credentials.json; do
  if [[ -e "${host}/${file}" ]]; then hidden+=(--ro-bind /dev/null "${HOME}/.codex/${file}"); fi
done
if [[ -d "${host}/secrets" ]]; then hidden+=(--tmpfs "${HOME}/.codex/secrets"); fi
exec bwrap --dev-bind / / --bind "${host}" "${HOME}/.codex" "${hidden[@]}" -- /usr/local/bin/codex "$@"
