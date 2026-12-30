#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
name=ai_agent-archive-check
mapfile -t files <script/ci/release_files.txt
for file in "${files[@]}"; do
  if [[ ! -e "${file}" ]]; then
    printf 'release_files.txt: missing %s\n' "${file}" >&2
    exit 1
  fi
done

scratch="$(mktemp -d)"
trap 'rm -rf -- "${scratch:?}"' EXIT
RELEASE_EXTRA_FILES="${files[*]}" bash .base/script/ci/release-archive.sh \
  .base/script/ci/release/archive.manifest "${scratch}/${name}"
(cd "${scratch}" && tar czf "${name}.tar.gz" "${name}" && zip -qr "${name}.zip" "${name}")

mkdir "${scratch}/tar.gz" "${scratch}/zip"
tar -xzf "${scratch}/${name}.tar.gz" -C "${scratch}/tar.gz"
unzip -q "${scratch}/${name}.zip" -d "${scratch}/zip"

for format in tar.gz zip; do
  printf '== %s\n' "${format}"
  (
    cd "${scratch}/${format}/${name}"
    just docker setup set --local image.rule_1 "string:${name}"
    just docker setup set --local project.name "${name}"
    just docker setup apply
    docker compose --env-file .env.generated config --format json |
      jq -e --arg name "${name}" '.name == $name and (.services.devel.volumes | any(.target | endswith("/.claude")))'
    just docker build
    [[ -s LICENSE ]] || { echo "LICENSE is missing" >&2; exit 1; }
  )
done
