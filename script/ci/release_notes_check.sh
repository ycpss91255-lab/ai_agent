#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
fail() { printf 'release_notes_check: %s\n' "$*" >&2; exit 1; }

changelog="$(mktemp)"
trap 'rm -f "${changelog}"' EXIT
printf '%s\n' '# Changelog' '' '## [Unreleased]' '' '- next' '' '## [v1x2.0]' '' '- other' '' \
  '## [v1.2.0]' '' '### Fixed' '- this' '' '## [v1.1.0] - 2026-01-01' '' '- old' '' '## [v1.0.0]' '' >"${changelog}"

expected=$'### Fixed\n- this'
for version in v1.2.0 v1.2.0-rc3; do
  [[ "$(script/ci/release_notes.sh "${version}" "${changelog}")" == "${expected}" ]] || fail "wrong notes for ${version}"
done
for version in v9.9.9 v1.0.0 v1.2; do
  if script/ci/release_notes.sh "${version}" "${changelog}" >/dev/null 2>&1; then fail "accepted ${version}"; fi
done

grep -Fq 'script/ci/release_notes.sh "${VERSION}" > notes.md' .github/workflows/main.yaml &&
  grep -Fq -- '--notes-file notes.md' .github/workflows/main.yaml || fail "the release does not use release_notes.sh"
if [[ "${GITHUB_REF:-}" == refs/tags/* ]]; then
  script/ci/release_notes.sh "${GITHUB_REF_NAME}" >/dev/null
fi
while read -r link; do
  [[ -e "doc/changelog/${link%%#*}" ]] || fail "broken link in the changelog: ${link}"
done < <(grep -oE '\]\([^)#][^)]*\)' doc/changelog/CHANGELOG.md | sed -E 's/^\]\((.*)\)$/\1/' | grep -v '^https\?:')
echo 'release_notes_check: ok'
