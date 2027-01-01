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
node "${model}" --worktrees >port &
server=$!
for i in {1..100}; do
  [[ ! -s port ]] || break
  sleep 0.1
done
[[ -s port ]]
url="http://localhost:$(cat port)"
provider='model_providers.fake={name="fake",base_url="'"${url}"'/v1",wire_api="responses"}'
cat >main/.git/hooks/pre-commit <<'HOOK'
#!/bin/bash
group="$(git branch --show-current)"
touch "../ready-${group}"
for i in {1..200}; do
  ready=(../ready-"${group%-*}"-*)
  if (( ${#ready[@]} == 3 )); then exit 0; fi
  sleep 0.1
done
exit 1
HOOK
chmod +x main/.git/hooks/pre-commit
for cli in claude codex; do
  pids=()
  for n in 1 2 3; do
    branch="${cli}-${n}"
    git -C main worktree add -q -b "${branch}" "../${branch}"
    (
      cd "${branch}"
      if [[ "${cli}" == claude ]]; then
        ANTHROPIC_API_KEY=fake ANTHROPIC_BASE_URL="${url}" timeout 60 claude -p --output-format json --allowedTools Bash -- "fixture ${branch}"
      else
        timeout 60 codex exec --json -s danger-full-access -c model=fake -c model_provider=fake -c "${provider}" "fixture ${branch}"
      fi
    ) >"${branch}.jsonl" </dev/null &
    pids+=("$!")
  done
  status=0
  for pid in "${pids[@]}"; do wait "${pid}" || status=$?; done
  if (( status )); then cat "${cli}"-*.jsonl; exit "${status}"; fi
  for n in 1 2 3; do
    branch="${cli}-${n}"
    if [[ "${cli}" == claude ]]; then
      jq -e '.type == "result" and .is_error == false and .result == "pong"' "${branch}.jsonl" >/dev/null
    else
      jq -es 'any(.[]; .item.type == "command_execution" and .item.exit_code == 0) and any(.[]; .item.text == "pong") and last.type == "turn.completed"' "${branch}.jsonl" >/dev/null
    fi
    [[ "$(git -C main diff --name-only HEAD "${branch}")" == result ]] || { cat "${branch}.jsonl"; exit 1; }
    [[ "$(git -C main show "${branch}:result")" == "${branch}" ]]
    [[ -z "$(git -C "${branch}" status --porcelain)" ]]
  done
done
