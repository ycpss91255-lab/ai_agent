#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  cd "${BATS_TEST_TMPDIR}"
  mkdir allowed allowed-other
  root="${PWD}/allowed"
  outside="${root}-other"
  mkdir -p allowed/repo/script
  cp -r /lint/local allowed/repo/script/
  cd allowed/repo
}

@test "one directory redirects the installer, Docker, buildx and temporary files" {
  export DOCKER_CONFIG="${outside}" BUILDX_CONFIG="${outside}" TMPDIR="${outside}" XDG_CACHE_HOME="${outside}"
  source script/local/one-directory.sh "${root}"
  [[ "${HOME}" == "${root}/home" && "${PATH}" == "${HOME}/.local/bin:"* ]]
  [[ "${DOCKER_CONFIG}" == "${root}/"* && "${BUILDX_CONFIG}" == "${DOCKER_CONFIG}/buildx" ]]
  [[ "${XDG_CACHE_HOME}" == "${root}/"* && "$(mktemp)" == "${root}/"* ]]
}

@test "one directory refuses a symlink before creating anything through it" {
  ln -s "${outside}" "${root}/home"
  run bash -c 'source script/local/one-directory.sh "$1"' bash "${root}"
  assert_failure
  assert_output --partial "${outside}"
  [[ -z "$(ls -A "${outside}")" ]]
}

@test "check lists all outside settings including symlink destinations and sibling prefixes" {
  ln -s "${outside}" "${root}/link"
  DOCKER_CONFIG="${root}/link/config" TMPDIR="${outside}/tmp" run python3 script/local/check.py "${root}"
  assert_failure
  assert_line --regexp "^outside DOCKER_CONFIG .* -> ${outside}/config$"
  assert_output --partial "${outside}/tmp"
}

@test "watch reports added and changed files but ignores the allowed tree" {
  echo old >"${outside}/existing"
  run python3 script/local/check.py "${root}" --watch "${BATS_TEST_TMPDIR}" -- bash -c 'echo new >"$1/existing"; touch "$1/new file" "$2/ok"' bash "${outside}" "${root}"
  assert_failure
  assert_output --partial "${outside}/existing"
  assert_output --partial "${outside}/new file"
  refute_output --partial "${root}/ok"
}

@test "watch returns the command status when nothing escaped" {
  run python3 script/local/check.py "${root}" --watch "${outside}" -- bash -c 'exit 7'
  assert_equal "${status}" 7
}

@test "one directory refuses an outside checkout before installation" {
  run bash -c 'source script/local/one-directory.sh "$1"' bash "${outside}"
  assert_failure
  assert_output --partial "${PWD}"
  [[ -z "$(ls -A "${outside}")" ]]
}

@test "one directory overrides inherited temporary directories" {
  export JUST_TEMPDIR="${outside}" TMP="${outside}" TEMP="${outside}"
  source script/local/one-directory.sh "${root}"
  assert_equal "${JUST_TEMPDIR}" "${TMPDIR}"
  assert_equal "${TMP}" "${TMPDIR}"
  assert_equal "${TEMP}" "${TMPDIR}"
}

@test "watch rejects the allowed directory and its descendants before running a command" {
  for dir in "${root}" "${root}/repo"; do
    run python3 script/local/check.py "${root}" --watch "${dir}" -- touch ran
    assert_failure
    assert_output --partial "outside the allowed directory"
    assert [ ! -e ran ]
  done
}
