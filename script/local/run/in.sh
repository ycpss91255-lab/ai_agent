#!/usr/bin/env bash
set -euo pipefail

name="${1:-}"
command="${2:-}"
shift "$(( $# < 2 ? $# : 2 ))"
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
if [[ ! "${name}" =~ ^[a-z0-9][a-z0-9_-]*$ || ! -f "data/profile/${name}/setup.local.toml" ]]; then
  {
    echo "just in: there is no profile '${name}'; create it with 'just setup profile NAME DIR'"
    for conf in data/profile/*/setup.local.toml; do
      [[ ! -e "${conf}" ]] || echo "  $(basename "$(dirname "${conf}")")"
    done
  } >&2
  exit 2
fi
export AI_AGENT_PROFILE="${name}"
case "${command}" in
  claude | codex | agy) exec ./script/local/run/agent.sh "${command}" "$@" ;;
  shell) exec ./script/local/run/agent.sh as-host-user bash "$@" ;;
  stop) exec ./script/local/run/profile_compose.sh down ;;
esac
echo "usage: just in ${name} claude|codex|agy|shell|stop" >&2
exit 2
