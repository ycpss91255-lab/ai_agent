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
  if (( status == 0 )) || ! grep -E 'docker-data: (overlay2 cannot mount on |BuildKit cannot create a read-only bind mount)' <<<"${output}"; then
    printf '%s\n' "${output}" >&2
    exit 1
  fi
  [[ -z "$(docker ps -aq --filter "label=com.docker.compose.project=${project}")" ]]
  rm -- "${dir}/.ai-agent-docker"
  rmdir -- "${dir}" "${parent}"
  exit
fi
image="$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
reject_clean() {
  local output status=0
  output="$(just setup docker-data clean "$1" 2>&1)" || status=$?
  [[ "$(cat "$1/ai-agent-default/keep")" == original ]]
  if (( status == 0 )) || [[ "${output}" != *"$2"* ]]; then
    echo "Expected cleanup to fail with '$2', got: ${output}" >&2
    exit 1
  fi
}

other="${parent}/other"
mkdir "${other}"
just setup docker-data "${other}"
echo original >"${other}/ai-agent-default/keep"
just setup docker-data "${parent}"
reject_clean "${other}" "select "
mv "${dir}" "${parent}/saved"
ln -s "${other}/ai-agent-default" "${dir}"
reject_clean "${parent}" "select "
unlink "${dir}"
mv "${parent}/saved" "${dir}"
rm -- "${other}/ai-agent-default/"{keep,.ai-agent-docker}
rmdir -- "${other}/ai-agent-default" "${other}"

echo original >"${dir}/keep"
mv "${dir}/.ai-agent-docker" "${parent}/marker"
reject_clean "${parent}" "invalid directory marker"
echo wrong >"${dir}/.ai-agent-docker"
reject_clean "${parent}" "invalid directory marker"
mv "${parent}/marker" "${dir}/.ai-agent-docker"
(
  flock 9
  reject_clean "${parent}" "already in use"
) 9<"${dir}"
rm -- "${dir}/keep"

probe() {
  docker run --rm --network none --user root --entrypoint bash "${@:2}" "${image}" -euc '
    mkdir -p /var/lib/docker
    cd /var/lib/docker
    echo ai-agent-default >.ai-agent-docker
    echo original >keep
    clean() { /usr/local/bin/docker-data clean ai-agent-default; }
    case "$1" in
      unmounted)
        if clean; then exit 1; fi
        [[ "$(cat keep)" == original ]] ;;
      nested)
        echo original >child/keep
        clean || true
        [[ ! -e keep && "$(cat child/keep)" == original ]] ;;
      owner)
        chown 1234:1234 .ai-agent-docker
        clean
        [[ "$(stat -c %u:%g .)" == 1234:1234 ]] ;;
    esac
  ' bash "$1"
}
probe unmounted
probe nested --tmpfs /var/lib/docker --tmpfs /var/lib/docker/child
probe owner --tmpfs /var/lib/docker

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
