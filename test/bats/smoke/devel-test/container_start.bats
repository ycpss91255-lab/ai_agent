#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  export PROC_DIR="${BATS_TEST_TMPDIR}/proc" READY_FILE="${BATS_TEST_TMPDIR}/ready" AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map"
  mkdir -p "${PROC_DIR}"/{1/ns,self/ns,sys/kernel} "${BATS_TEST_TMPDIR}/bin"
  touch "${PROC_DIR}/container" "${PROC_DIR}/host"
  ln -s ../../container "${PROC_DIR}/self/ns/mnt"
  ln -s ../../container "${PROC_DIR}/1/ns/mnt"
  echo 32768 >"${PROC_DIR}/sys/kernel/pid_max"
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  printf '#!/bin/sh\n[ "$1" != rm ] || exit 0\n[ "$1" != sh ] || exec "$@"\nexec /usr/bin/sudo "$@"\n' >"${BATS_TEST_TMPDIR}/bin/sudo"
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

@test "the container is ready once its pids are spread" {
  printf '#!/bin/sh\n[ "$1" != sh ] || { [ -e "${READY_FILE}" ] || echo spread >>"${READY_FILE}.before"; exit 1; }\n[ "$1" = rm ] || exec /usr/bin/sudo "$@"\n' >"${BATS_TEST_TMPDIR}/bin/sudo"
  run entrypoint
  assert [ -e "${READY_FILE}" ]
  assert [ -s "${READY_FILE}.before" ]
}

@test "the container is ready without sudo" {
  printf '#!/bin/sh\nexit 1\n' >"${BATS_TEST_TMPDIR}/bin/sudo"
  DOCKER_HOST=unix:///none run entrypoint
  assert [ -e "${READY_FILE}" ]
}

@test "the user owns the runtime directory Docker made for the sockets" {
  export XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}/run/"
  /usr/bin/sudo install -d -m 0755 -o 0 -g 0 "${XDG_RUNTIME_DIR}"
  run entrypoint
  assert_success
  assert_equal "$(stat -c '%u %a' "${XDG_RUNTIME_DIR}")" "$(id -u) 700"
  /usr/bin/sudo chown 0:0 "${XDG_RUNTIME_DIR}"
  /usr/bin/sudo chmod 0755 "${XDG_RUNTIME_DIR}"
  echo "0 1000 1" >"${AS_HOST_USER_UID_MAP}"
  run entrypoint
  assert_equal "$(stat -c '%u %a' "${XDG_RUNTIME_DIR}")" "0 700"
}

@test "a runtime directory of the host or of somebody else stays as it is" {
  export XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}/run"
  /usr/bin/sudo install -d -m 0755 -o 0 -g 0 "${XDG_RUNTIME_DIR}"
  printf '#!/bin/sh\necho /run/user\n' >"${BATS_TEST_TMPDIR}/bin/findmnt"
  chmod +x "${BATS_TEST_TMPDIR}/bin/findmnt"
  run entrypoint
  assert_success
  assert_equal "$(stat -c '%u %a' "${XDG_RUNTIME_DIR}")" "0 755"
  rm "${BATS_TEST_TMPDIR}/bin/findmnt"
  /usr/bin/sudo chmod 1777 "${XDG_RUNTIME_DIR}"
  run entrypoint
  assert_success
  assert_equal "$(stat -c '%u %a' "${XDG_RUNTIME_DIR}")" "0 1777"
}
