#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
mkdir -p "${HOME}/.claude" "${HOME}/.codex" "${HOME}/.gemini" "${HOME}/.agents"

snapshot="${repo}/data/host-claude"
mkdir -p "${snapshot}"
chmod 0700 "${snapshot}"
if [[ -s "${HOME}/.claude.json" ]] && ! grep -qs '"\./data/memory/host-claude"' "${repo}/setup.local.toml"; then
  install -m 0600 "${HOME}/.claude.json" "${snapshot}/claude.json"
else
  rm -f "${snapshot}/claude.json"
fi
