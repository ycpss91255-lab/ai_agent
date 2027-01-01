#!/usr/bin/env bash
set -euo pipefail

[[ "${PWD}" == "${HOME}/allowed/ai_agent" && $# == 1 ]] || exit 2
outside="${HOME}/outside"
root="${PWD%/*}"
source script/local/one-directory.sh "${root}"
trap 'if [[ -f .env.generated ]]; then just docker stop; fi' EXIT
mkdir -p "${HOME}/projects"
eval "$1"
[[ "$(command -v just)" == "${HOME}/.local/bin/just" ]]
if output="$(just check .. --watch .. -- touch ran 2>&1)"; then exit 1; fi
grep -F "outside the allowed directory" <<<"${output}"
[[ ! -e ran ]]
just setup slug
just setup workspace ~/projects
just setup memory separate
just check ..
just docker build
mkdir -p "${HOME}/next"
just setup workspace ~/next
[[ "$(just run shell -c pwd)" == "${HOME}/next" ]]
just docker stop
just setup profile old ~/projects separate
touch setup.toml
just docker setup apply
if output="$(just check .. 2>&1)"; then exit 1; fi
grep -F 'just setup profile old DIR' <<<"${output}"
cp data/profile/old/setup.local.toml old.conf
echo '[broken' >>data/profile/old/setup.local.toml
just run shell -c true
cp old.conf data/profile/old/setup.local.toml
just in old shell -c true
just in old stop
just run shell -c true
just check ..
for cli in claude codex agy; do just run "${cli}" --version; done
just check ..
just setup mount "${outside}" /var/lib/docker ro
if output="$(just check .. 2>&1)"; then exit 1; fi
grep -F "outside" <<<"${output}" | grep -F -- "${outside}"
if output="$(just run shell -c true 2>&1)"; then exit 1; fi
grep -F "outside" <<<"${output}" | grep -F -- "${outside}"
just setup mount "${outside}" off
just docker stop
just setup mode host
reject_host_mount() {
  local output
  if output="$("$@" 2>&1)"; then exit 1; fi
  grep -F 'outside' <<<"${output}" | grep -F ' /tmp /tmp'
}
reject_host_mount just check ..
reject_host_mount just run shell -c true
just setup mode container
just check ..
trap - EXIT
docker rmi "$(sed -n 's/^DOCKER_HUB_USER=//p' .env.generated)/$(sed -n 's/^IMAGE_NAME=//p' .env.generated):devel"
cd ..
rm -rf ai_agent
echo "one_directory_check: ok"
