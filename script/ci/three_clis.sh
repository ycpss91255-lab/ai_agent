#!/usr/bin/env bash
set -euo pipefail

model="$(realpath "$1")"
dir="$(mktemp -d)"
cleanup() {
  if [[ -n "${server:-}" ]]; then kill "${server}" || true; fi
  rm -rf -- "${dir}"
}
trap cleanup EXIT
cd "${dir}"
git init -q main
git -C main config user.name fixture
git -C main config user.email fixture.invalid
git -C main commit -qm initial --allow-empty
node "${model}" --worktrees &
server=$!
for i in {1..100}; do
  if curl -fsS http://127.0.0.1:8123/ >/dev/null 2>&1; then break; fi
  sleep 0.1
done
kill -0 "${server}"
provider='model_providers.fake={name="fake",base_url="http://127.0.0.1:8123/v1",wire_api="responses"}'
for cli in claude codex; do
  pids=()
  for n in 1 2 3; do
    branch="${cli}-${n}"
    git -C main worktree add -q -b "${branch}" "../${branch}"
    (
      cd "${branch}"
      if [[ "${cli}" == claude ]]; then
        ANTHROPIC_API_KEY=fake ANTHROPIC_BASE_URL=http://127.0.0.1:8123 timeout 60 claude -p --allowedTools Bash -- "fixture ${branch}"
      else
        timeout 60 codex exec -s danger-full-access -c model=fake -c model_provider=fake -c "${provider}" "fixture ${branch}"
      fi
    ) >"${branch}.log" 2>&1 &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do wait "${pid}" || { cat "${cli}"-*.log; exit 1; }; done
  for n in 1 2 3; do
    branch="${cli}-${n}"
    grep -Fxq pong "${branch}.log"
    [[ "$(git -C main diff --name-only HEAD "${branch}")" == result ]] || { cat "${branch}.log"; exit 1; }
    [[ "$(git -C main show "${branch}:result")" == "${branch}" ]]
    [[ -z "$(git -C "${branch}" status --porcelain)" ]]
  done
done
