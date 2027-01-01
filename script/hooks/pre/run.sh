#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"

root=./data
conf="${repo}/setup.local.toml"
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  conf="${repo}/${root#./}/setup.local.toml"
fi
if [[ -s "${repo}/${root#./}/login/enabled" && "${1:-}" != just-run ]]; then
  echo "just docker run: it would use the host's logins, but this checkout keeps them separate; use 'just run' instead" >&2
  exit 1
fi
if [[ -e "${repo}/${root#./}/mode" && "${1:-}" != just-run ]]; then
  echo "just docker run: it would not use the host mode of this checkout; use 'just run' instead" >&2
  exit 1
fi
if [[ -f "${repo}/${root#./}/docker-data" && "${1:-}" != just-run ]]; then
  echo "just docker run: use just run to mount the inner Docker data directory" >&2
  exit 1
fi
snapshot="${repo}/${root#./}/host-claude"
separate=0
if grep -Fqs "\"${root}/memory/host-claude\"" "${conf}"; then
  separate=1
fi
if [[ "${separate}" == 0 || -e "${repo}/${root#./}/home" ]]; then
  mkdir -p "${HOME}/.claude" "${HOME}/.codex" "${HOME}/.gemini" "${HOME}/.agents" "${HOME}/.config/gh"
fi
if (( separate )); then
  rm -f "${snapshot}/claude.json" "${snapshot}/gitconfig"
  exit 0
fi
mkdir -p "${snapshot}"
chmod 0700 "${snapshot}"
for file in claude.json gitconfig; do
  if [[ -s "${HOME}/.${file}" ]]; then
    install -m 0600 "${HOME}/.${file}" "${snapshot}/${file}"
  else
    rm -f "${snapshot}/${file}"
  fi
done
