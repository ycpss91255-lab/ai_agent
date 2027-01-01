#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then root="data/profile/${AI_AGENT_PROFILE}"; fi
case "${1:-}" in
  on) mkdir -p "${root}" && touch "${root}/sessions" ;;
  off) rm -f "${root}/sessions" ;;
  *)
    echo "usage: just setup sessions on|off" >&2
    exit 2
    ;;
esac
echo "setup sessions: $1. A running container keeps the old setting until you run 'just docker stop', or 'just in NAME stop' for a profile."
