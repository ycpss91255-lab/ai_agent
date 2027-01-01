#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
mkdir -p "${HOME}/.claude" "${HOME}/.codex" "${HOME}/.gemini" "${HOME}/.agents" "${HOME}/.config/gh"

snapshot="${repo}/data/host-claude"
mkdir -p "${snapshot}"
chmod 0700 "${snapshot}"
for file in claude.json gitconfig; do
  if [[ -s "${HOME}/.${file}" ]] && ! grep -qs '"\./data/memory/host-claude"' "${repo}/setup.local.toml"; then
    install -m 0600 "${HOME}/.${file}" "${snapshot}/${file}"
  else
    rm -f "${snapshot}/${file}"
  fi
done
