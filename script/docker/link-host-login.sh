#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob dotglob

host="${HOST_HOME:-/run/host-home}"
separate() { [[ -d "${host}/$1" && ! "${host}/$1" -ef "${HOME}/$1" ]]; }
link() {
  local entry own target dirs="$2" files="$3"
  separate "$1" || return 0
  mkdir -p "${HOME}/$1"
  for entry in ${dirs}; do
    [[ -e "${host}/$1/${entry}" || -L "${host}/$1/${entry}" ]] || (umask 077 && mkdir -p "${host}/$1/${entry}")
  done
  for own in "${HOME}/$1"/*; do
    entry="${own##*/}"
    [[ -L "${own}" && ! -e "${own}" ]] || continue
    [[ " ${files} " == *" ${entry} "* && ! -L "${host}/$1/${entry}" ]] || rm -f -- "${own}"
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
  for entry in ${files}; do
    own="${HOME}/$1/${entry}"
    [[ -e "${own}" || -L "${own}" ]] || ln -sT -- "${host}/$1/${entry}" "${own}" 2>/dev/null || [[ -e "${own}" || -L "${own}" ]]
  done
}

link .claude "projects plugins skills agents commands plans" "settings.json CLAUDE.md history.jsonl keybindings.json"
link .codex "sessions memories skills" "config.toml AGENTS.md history.jsonl session_index.jsonl state_5.sqlite thread_history_1.sqlite memories_1.sqlite"
link .gemini "antigravity-cli config" "GEMINI.md"
link .gemini/antigravity-cli "conversations brain" "settings.json history.jsonl conversation_summaries.db"

settings="${HOME}/.claude/.claude.json"
snapshot="${HOST_CLAUDE_JSON:-/run/host-claude/claude.json}"
if separate .claude && [[ ! -e "${settings}" && -s "${snapshot}" ]]; then
  trap 'rm -f -- "${settings}.$$"' EXIT
  (umask 077 && jq 'del(.oauthAccount, .primaryApiKey)' "${snapshot}" >"${settings}.$$")
  ln -T -- "${settings}.$$" "${settings}" 2>/dev/null || [[ -e "${settings}" ]]
fi
