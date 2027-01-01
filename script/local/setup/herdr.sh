#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
root=data
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then root="data/profile/${AI_AGENT_PROFILE}"; fi
case "${1:-}" in
  on) mkdir -p "${root}" && touch "${root}/herdr" ;;
  off) rm -f "${root}/herdr" ;;
  *)
    echo "usage: just setup herdr on|off" >&2
    exit 2
    ;;
esac
echo "setup herdr: $1. A running container keeps the old setting until you run 'just docker stop', or 'just in NAME stop' for a profile."
