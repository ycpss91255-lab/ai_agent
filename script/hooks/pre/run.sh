#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
mkdir -p "${HOME}/.claude" "${HOME}/.codex" "${HOME}/.gemini" "${HOME}/.agents" "${HOME}/.config/gh"

root=./data
conf="${repo}/setup.local.toml"
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  conf="${repo}/${root#./}/setup.local.toml"
fi
snapshot="${repo}/${root#./}/host-claude"
mkdir -p "${snapshot}"
chmod 0700 "${snapshot}"
for file in claude.json gitconfig; do
  if [[ -s "${HOME}/.${file}" ]] && ! grep -Fqs "\"${root}/memory/host-claude\"" "${conf}"; then
    install -m 0600 "${HOME}/.${file}" "${snapshot}/${file}"
  else
    rm -f "${snapshot}/${file}"
  fi
done
