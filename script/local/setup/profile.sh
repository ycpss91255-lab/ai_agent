#!/usr/bin/env bash
set -euo pipefail

name="${1:-}"
dir="${2:-}"
mode="${3:-}"
valid=1
[[ "${mode}" == login || $# -le 3 ]] || valid=0
for cli in "${@:4}"; do [[ "${cli}" =~ ^(claude|codex|agy)$ ]] || valid=0; done
if [[ ${valid} == 0 || ! "${name}" =~ ^[a-z0-9][a-z0-9_-]{0,30}$ || -z "${dir}" || ! "${mode}" =~ ^(shared|separate|login)?$ ]]; then
  echo "usage: just setup profile NAME DIR [shared|separate|login [claude|codex|agy ...]]; the name has lowercase letters, digits, - and _" >&2
  exit 2
fi
dir="$(cd -P -- "${dir}" && pwd)"
cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
state="data/profile/${name}"
conf="${state}/setup.local.toml"
export AI_AGENT_PROFILE="${name}"

[[ -f .env.generated ]] || ./script/setup.sh apply
image="$(sed -n 's/^IMAGE_NAME=//p' .env.generated)"
project="$(sed -n 's/^PROJECT_NAME=//p' .env.generated)"
old="$(sed -n 's/^PROJECT_NAME=//p' "${state}/.env.generated" 2>/dev/null || true)"
if [[ -n "${old}" && "${old}" != "${project}-${name}" && -n "$(docker ps -aq --filter "label=com.docker.compose.project=${old}")" ]]; then
  echo "setup profile: the name of this checkout changed while ${name} has a container; run 'just in ${name} stop' first" >&2
  exit 1
fi

mkdir -p "${state}"
chmod 0700 "${state}"
ln -sfn ../../../setup.toml "${state}/setup.toml"
if [[ ! -e "${conf}" ]]; then
  trap 'rm -f -- "${conf}"' EXIT
  mode="${mode:-shared}"
  if [[ -e setup.local.toml ]]; then cp setup.local.toml "${conf}"; fi
  for file in mounts home; do
    if [[ -e "data/${file}" ]]; then cp "data/${file}" "${state}/${file}"; fi
  done
fi
./script/setup.sh set --base-path "./${state}" --local image.rule_1 "string:${image}"
./script/setup.sh set --base-path "./${state}" --local project.name "${project}-${name}"
./script/local/setup/workspace.sh "${dir}"
if [[ -n "${mode}" ]]; then ./script/local/setup/memory.sh "${mode}" "${@:4}"; fi
./script/setup.sh apply --local-conf "${conf}" -o "${state}"
trap - EXIT
echo "setup profile: ${name} uses ${dir}. Start it with 'just in ${name} claude'. A running container keeps the old setting until you run 'just in ${name} stop'."
