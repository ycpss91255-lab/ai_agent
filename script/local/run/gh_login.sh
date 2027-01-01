#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
conf=./setup.local.toml
root=./data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then
  root="./data/profile/${AI_AGENT_PROFILE}"
  conf="${root}/setup.local.toml"
fi
file="${HOME}/.config/gh/hosts.yml"
if [[ ! -r "${file}" ]] || ! command -v gh >/dev/null || grep -Fqs "\"${root}/memory/gh\"" "${conf}"; then exit 0; fi
hosts="$(awk '
  function report() { if (active != "" && !("" in token) && !(active in token)) { printf "%s%s", separator, host; separator = ", " } }
  { key = $1; sub(/:$/, "", key); gsub(/"/, "", key) }
  /^[^ #]/ { report(); host = key; active = section = account = ""; split("", token) }
  /^    [^ ]/ { section = key; account = ""; if (key == "user") { active = $2; gsub(/"/, "", active) } }
  /^        [^ ]/ && section == "users" { account = key }
  (/^    [^ ]/ || /^            [^ ]/) && key ~ /^(refreshable_)?oauth_token$/ { token[account] }
  END { report() }
' "${file}")"
if [[ -n "${hosts}" ]]; then
  echo "just run: gh is not logged in to ${hosts} in the container, because the host keeps that login in its keyring; to share it, run 'gh auth login --insecure-storage' on the host, which stores the token in plain text" >&2
fi
