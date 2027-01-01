#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../.."
[[ "$(just setup docker-data)" == off ]] || { echo "Run in a fresh checkout with docker-data off" >&2; exit 1; }
if [[ -f .env.generated ]]; then
  project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
  [[ -z "$(docker ps -aq --filter "label=com.docker.compose.project=${project}")" ]] || exit 1
fi
parent="$(mktemp -d "${1:?choose a local directory}/docker-data.XXXXXXXX")"
dir="${parent}/ai-agent-default"
just setup docker-data "${parent}"
if [[ "${2:-}" == unsupported ]]; then
  status=0
  output="$(just run shell -c true 2>&1)" || status=$?
  if (( status == 0 )); then
    echo "Docker started on unsupported storage" >&2
    just docker stop
    just setup docker-data clean "${parent}"
  fi
  just setup docker-data off
  (( status != 0 ))
  grep -E 'overlay2|BuildKit' <<<"${output}"
  rm -- "${dir}/.ai-agent-docker"
  rmdir -- "${dir}" "${parent}"
  exit
fi
just run shell -c 'docker info --format "{{.Driver}} {{.DockerRootDir}}"' | grep -Fx 'overlay2 /var/lib/docker'
./script/local/run/compose.sh exec -T -u root devel test -f /var/lib/docker/.ai-agent-docker
build='set -e
cd "$(mktemp -d)"
echo test >payload
printf "FROM scratch\nCOPY payload /payload\n" >Dockerfile
DOCKER_BUILDKIT=1 docker build --progress=plain -t docker-data-check .'
just run shell -c "${build}"
if just setup docker-data clean "${parent}"; then exit 1; fi
docker wait "$(./script/local/run/compose.sh ps -q devel)" >"${parent}/status" &
watcher=$!
just docker stop
wait "${watcher}"
status="$(<"${parent}/status")"
rm -- "${parent}/status"
just run shell -c 'docker image inspect docker-data-check --format "{{.Id}}"'
just run shell -c "${build}" 2>&1 | grep -F CACHED
just docker stop
just setup docker-data clean "${parent}"
[[ -O "${dir}" && "$(stat -c %a "${dir}")" == 700 ]]
[[ "$(ls -A "${dir}")" == .ai-agent-docker ]]
just setup docker-data off
rm -- "${dir}/.ai-agent-docker"
rmdir -- "${dir}" "${parent}"
echo "docker-data: container exit status ${status}"
[[ "${status}" == 0 || "${status}" == 143 ]]
