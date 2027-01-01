#!/usr/bin/env bash
set -euo pipefail

host="${HOST_HOME:-/run/host-home}/.claude"
settings="${HOME}/.claude/.claude.json"
snapshot="${HOST_CLAUDE_JSON:-/run/host-claude/claude.json}"
if [[ -d "${host}" && ! "${host}" -ef "${HOME}/.claude" && ! -e "${settings}" && -s "${snapshot}" ]]; then
  trap 'rm -f -- "${settings}.$$"' EXIT
  (umask 077 && jq 'del(.oauthAccount, .primaryApiKey)' "${snapshot}" >"${settings}.$$")
  ln -T -- "${settings}.$$" "${settings}" 2>/dev/null || [[ -e "${settings}" ]]
fi
