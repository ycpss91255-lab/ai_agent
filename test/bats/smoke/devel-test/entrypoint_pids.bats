#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  export PROC_DIR="${BATS_TEST_TMPDIR}/proc"
  mkdir -p "${PROC_DIR}"/{1/ns,self/ns,sys/kernel} "${BATS_TEST_TMPDIR}/bin"
  touch "${PROC_DIR}/container" "${PROC_DIR}/host"
  ln -s ../../container "${PROC_DIR}/self/ns/mnt"
  ln -s ../../container "${PROC_DIR}/1/ns/mnt"
  echo 32768 >"${PROC_DIR}/sys/kernel/pid_max"
  printf '#!/bin/sh\n[ "$1" != sh ] || exec "$@"\n' >"${BATS_TEST_TMPDIR}/bin/sudo"
  printf '#!/bin/sh\nexit 0\n' | tee "${BATS_TEST_TMPDIR}/bin/docker" >"${BATS_TEST_TMPDIR}/bin/nohup"
  chmod +x "${BATS_TEST_TMPDIR}/bin/"*
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

entrypoint() { HOME="${BATS_TEST_TMPDIR}" bash -euo pipefail -c 'before="${BASHPID}"; source /entrypoint.sh true >/dev/null 2>&1; sh -c "echo \$((\$\$ - ${before}))"; :'; }

@test "every container starts its pids at a place of its own" {
  run entrypoint
  assert_success
  first="$(cat "${PROC_DIR}/sys/kernel/ns_last_pid")"
  assert [ "${first}" -ge 1000 ]
  assert [ "${first}" -lt 32768 ]
  run entrypoint
  run entrypoint
  assert [ "$(cat "${PROC_DIR}/sys/kernel/ns_last_pid")" != "${first}" ]
}

@test "the host's pids are left alone when the container shares them" {
  ln -sfn ../../host "${PROC_DIR}/1/ns/mnt"
  run entrypoint
  assert_success
  assert [ ! -e "${PROC_DIR}/sys/kernel/ns_last_pid" ]
}

@test "a container that cannot choose its pids uses some up instead" {
  mkdir "${PROC_DIR}/sys/kernel/ns_last_pid"
  run entrypoint
  assert_success
  assert [ "${output}" -gt 200 ]
}
