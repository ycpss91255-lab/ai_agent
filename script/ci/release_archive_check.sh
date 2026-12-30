#!/usr/bin/env bash
set -euo pipefail

name="${1:?usage: release_archive_check.sh NAME OUTPUT_DIR}"
output="$(realpath -- "${2:?usage: release_archive_check.sh NAME OUTPUT_DIR}")"
image=ai_agent-archive-check
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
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
(cd "${scratch}" && tar czf "${name}.tar.gz" "${name}" && zip -qry "${name}.zip" "${name}")

mkdir "${scratch}/tar.gz" "${scratch}/zip"
tar -xzf "${scratch}/${name}.tar.gz" -C "${scratch}/tar.gz"
unzip -q "${scratch}/${name}.zip" -d "${scratch}/zip"

for format in tar.gz zip; do
  printf '== %s\n' "${format}"
  (
    cd "${scratch}/${format}/${name}"
    just docker setup set --local image.rule_1 "string:${image}"
    just docker setup set --local project.name "${image}"
    just docker setup apply
    docker compose --env-file .env.generated config --format json |
      jq -e --arg name "${image}" '.name == $name and (.services.devel.volumes | any(.target | endswith("/.claude")))'
    just docker build
    [[ -s LICENSE ]] || { echo "LICENSE is missing" >&2; exit 1; }
  )
done

cp -- "${scratch}/${name}.tar.gz" "${scratch}/${name}.zip" "${output}/"
