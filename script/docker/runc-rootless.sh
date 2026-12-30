#!/usr/bin/env bash
set -euo pipefail

prev=""
for arg in "$@"; do
  if [[ "${prev}" == --bundle && -f "${arg}/config.json" ]]; then
    floor="$(cat /proc/self/oom_score_adj)"
    spec="$(jq --argjson floor "${floor}" \
      '.process.oomScoreAdj = ([.process.oomScoreAdj // 0, $floor] | max)' "${arg}/config.json")"
    printf '%s\n' "${spec}" >"${arg}/config.json"
  fi
  prev="${arg}"
done
exec /usr/sbin/runc "$@"
