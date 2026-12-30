#!/usr/bin/env bash
set -euo pipefail

prev=""
for arg in "$@"; do
  if [[ "${prev}" == --bundle && -f "${arg}/config.json" ]]; then
    python3 -I - "${arg}/config.json" "$(cat /proc/self/oom_score_adj)" <<'PY'
import json, sys
path, floor = sys.argv[1], int(sys.argv[2])
with open(path, encoding="utf-8") as f:
    spec = json.load(f)
process = spec["process"]
process["oomScoreAdj"] = max(process.get("oomScoreAdj") or 0, floor)
with open(path, "w", encoding="utf-8") as f:
    json.dump(spec, f)
PY
  fi
  prev="${arg}"
done
exec /usr/sbin/runc "$@"
