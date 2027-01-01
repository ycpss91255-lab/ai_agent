#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "${repo}/script" "${BATS_TEST_TMPDIR}/bin" "${BATS_TEST_TMPDIR}/dir/a b"
  cp -r /lint/local "${repo}/script/local"
  echo "USER_NAME=me" >"${repo}/.env.generated"
  printf '#!/bin/sh\necho "${COMPOSE-5.8.1}"\n' >"${BATS_TEST_TMPDIR}/bin/docker"
  chmod +x "${BATS_TEST_TMPDIR}/bin/docker"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
  cd "${BATS_TEST_TMPDIR}/dir"
}

mount_dir() { bash "${repo}/script/local/setup/mount.sh" "$@"; }
home() { bash "${repo}/script/local/setup/home.sh" "$@"; }

@test "just setup mount keeps the path by default and can be repeated, listed and undone" {
  dir="${BATS_TEST_TMPDIR}/dir"
  run mount_dir .
  assert_success
  assert_output --partial "just docker stop"
  run mount_dir "a b" /x/y ro
  assert_success
  run mount_dir "${dir}/"
  assert_success
  run mount_dir
  assert_success
  assert_output "${dir} -> ${dir} (rw)
${dir}/a b -> /x/y (ro)"
  run mount_dir "${dir}" ro
  run mount_dir
  assert_line "${dir} -> ${dir} (ro)"
  rmdir "${dir}/a b"
  run mount_dir "a b" off
  assert_success
  run mount_dir
  assert_output "${dir} -> ${dir} (ro)"
  run mount_dir "a b" off
  assert_failure
}

@test "just setup mount keeps the path of a symlink" {
  ln -s dir "${BATS_TEST_TMPDIR}/link"
  run mount_dir "${BATS_TEST_TMPDIR}/link"
  run mount_dir
  assert_output "${BATS_TEST_TMPDIR}/link -> ${BATS_TEST_TMPDIR}/link (rw)"
}

@test "just setup mount refuses what it cannot mount" {
  mkdir $'t\tab'
  for args in gone "./gone /x" ". relative" ". /x both" ". /x ro more" ". /x off" $'t\tab' ". /"; do
    IFS=' ' read -ra words <<<"${args}"
    [[ "${args}" != t* ]] || words=("${args}")
    run mount_dir "${words[@]}"
    assert_failure
  done
  for target in /home/me /home /home/me/../me/; do
    run mount_dir . "${target}"
    assert_failure
    assert_output --partial "just setup home"
  done
  assert [ ! -e "${repo}/data/mounts" ]
}

@test "just setup home is off until it is chosen and can be undone" {
  run mount_dir
  assert_output ""
  run home
  assert_success
  assert_output --partial "keys"
  assert_output --partial "just docker stop"
  run mount_dir
  assert_output "${HOME} -> /home/me (rw)"
  run home off
  assert_success
  run mount_dir
  assert_output ""
  run home ro
  assert_failure
}

@test "just setup home needs a Compose that can replace the list of mounts" {
  COMPOSE=2.24.3 run home
  assert_failure
  assert_output --partial "2.24.4"
  assert [ ! -e "${repo}/data/home" ]
  COMPOSE=v2.24.4 run home
  assert_success
}
