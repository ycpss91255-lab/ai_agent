#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
case "${1:-}" in
  on) mkdir -p data && touch data/herdr ;;
  off) rm -f data/herdr ;;
  *)
    echo "usage: just setup herdr on|off" >&2
    exit 2
    ;;
esac
echo "setup herdr: $1. A running container keeps the old setting until you run 'just docker stop', or 'just in NAME stop' for a profile."
