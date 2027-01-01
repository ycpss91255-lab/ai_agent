#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
case "${1:-}" in
  on) mkdir -p data && touch data/sessions ;;
  off) rm -f data/sessions ;;
  *)
    echo "usage: just setup sessions on|off" >&2
    exit 2
    ;;
esac
echo "setup sessions: $1. A running container keeps the old setting until you run 'just docker stop', or 'just in NAME stop' for a profile."
