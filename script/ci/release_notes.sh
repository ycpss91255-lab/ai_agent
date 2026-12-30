#!/usr/bin/env bash
set -euo pipefail

version="${1%-rc*}"
changelog="${2:-doc/changelog/CHANGELOG.md}"
notes="$(awk -v heading="## [${version}]" '
  /^## / { inside = (index($0, heading) == 1); next }
  inside' "${changelog}")"
notes="${notes#"${notes%%[![:space:]]*}"}"
if [[ -z "${notes}" ]]; then
  printf 'release_notes: %s has no section for %s\n' "${changelog}" "${version}" >&2
  exit 1
fi
printf '%s\n' "${notes}"
