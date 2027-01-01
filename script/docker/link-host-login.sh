#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob dotglob

host="${HOST_HOME:-/run/host-home}"
separate() { [[ -d "${host}/$1" && ! "${host}/$1" -ef "${HOME}/$1" ]]; }
link() {
  local entry own target
  separate "$1" || return 0
  mkdir -p "${HOME}/$1"
  for own in "${HOME}/$1"/*; do
    if [[ -L "${own}" && ! -e "${own}" ]]; then rm -f -- "${own}"; fi
  done
  for entry in "${host}/$1"/*; do
    own="${HOME}/$1/${entry##*/}"
    case "$1/${entry##*/}" in
      .claude/.credentials.json | .claude/.claude.json | .claude/backups | .claude/remote-settings.json* | .claude/policy-limits.json* | \
        .codex/auth.json* | .codex/auth.lock | .codex/.credentials.json | .gemini/oauth_creds.json | .gemini/google_accounts.json | \
        .gemini/antigravity-cli | */antigravity-oauth-token | *-wal | *-shm) continue ;;
    esac
    target="${entry}"
    if [[ -L "${entry}" && ! -e "${entry}" && "$(readlink -- "${entry}")" != /* ]]; then target="$(readlink -- "${entry}")"; fi
    [[ -e "${own}" || -L "${own}" ]] || ln -sT -- "${target}" "${own}" 2>/dev/null || [[ -e "${own}" || -L "${own}" ]]
  done
}

link .claude
link .codex
link .gemini
link .gemini/antigravity-cli

settings="${HOME}/.claude/.claude.json"
snapshot="${HOST_CLAUDE_JSON:-/run/host-claude/claude.json}"
if separate .claude && [[ ! -e "${settings}" && -s "${snapshot}" ]]; then
  trap 'rm -f -- "${settings}.$$"' EXIT
  (umask 077 && jq 'del(.oauthAccount, .primaryApiKey)' "${snapshot}" >"${settings}.$$")
  ln -T -- "${settings}.$$" "${settings}" 2>/dev/null || [[ -e "${settings}" ]]
fi
