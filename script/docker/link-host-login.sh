#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob dotglob

host="${HOST_HOME:-/run/host-home}"
link() {
  local entry own
  [[ -d "${host}/$1" ]] || return 0
  mkdir -p "${HOME}/$1"
  for own in "${HOME}/$1"/*; do
    if [[ -L "${own}" && ! -e "${own}" ]]; then rm -f -- "${own}"; fi
  done
  for entry in "${host}/$1"/*; do
    own="${HOME}/$1/${entry##*/}"
    case "$1/${entry##*/}" in
      .claude/.credentials.json | .claude/.claude.json | .codex/auth.json* | .codex/auth.lock | .gemini/antigravity-cli | \
        */antigravity-oauth-token | *-wal | *-shm) continue ;;
    esac
    [[ -e "${own}" || -L "${own}" ]] || ln -s -- "${entry}" "${own}" 2>/dev/null || [[ -L "${own}" ]]
  done
}

link .claude
link .codex
link .gemini
link .gemini/antigravity-cli

settings="${HOME}/.claude/.claude.json"
snapshot="${HOST_CLAUDE_JSON:-/run/host-claude/claude.json}"
if [[ -d "${host}/.claude" && ! -e "${settings}" && -s "${snapshot}" ]]; then
  (umask 077 && jq 'del(.oauthAccount)' "${snapshot}" >"${settings}.$$" && mv -n -- "${settings}.$$" "${settings}")
fi
