#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  bundle="${BATS_TEST_TMPDIR}/bundle"
  mkdir -p "${bundle}" "${BATS_TEST_TMPDIR}/bin"
  export AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map" PROC_DIR="${BATS_TEST_TMPDIR}"
}

spec() { echo "{\"process\":{\"oomScoreAdj\":$1}}" >"${bundle}/config.json"; }

create_with_own_score() {
  bash -c 'echo "$1" >/proc/self/oom_score_adj; runc-rootless create --bundle "$2" probe' bash "$1" "${bundle}"
}

source_entrypoint() {
  local name
  for name in sudo docker; do
    printf '#!/bin/sh\necho "%s $*"\n' "${name}" >"${BATS_TEST_TMPDIR}/bin/${name}"
    chmod +x "${BATS_TEST_TMPDIR}/bin/${name}"
  done
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" bash -c '. /entrypoint.sh'
}

@test "runc-rootless raises a score below its own" {
  spec 0
  run create_with_own_score 300
  assert_equal "$(jq .process.oomScoreAdj "${bundle}/config.json")" "300"
}

@test "runc-rootless keeps a score above its own" {
  spec 500
  run create_with_own_score 300
  refute_output --partial "command not found"
  assert_equal "$(jq .process.oomScoreAdj "${bundle}/config.json")" "500"
}

@test "runc-rootless keeps 64-bit integers intact" {
  echo '{"process":{"oomScoreAdj":0,"rlimits":[{"type":"RLIMIT_MEMLOCK","hard":18446744073709551615}]}}' >"${bundle}/config.json"
  run create_with_own_score 300
  run cat "${bundle}/config.json"
  assert_output --partial "18446744073709551615"
  assert_output --regexp '"oomScoreAdj": ?300'
}

@test "runc-rootless passes other calls to runc" {
  run runc-rootless --version
  assert_success
  assert_output --partial "runc version"
}

@test "the inner dockerd uses runc-rootless under rootless Docker" {
  echo "0 1000 1" >"${AS_HOST_USER_UID_MAP}"
  run source_entrypoint
  assert_success
  assert_output --partial "dockerd --add-runtime=rootless=/usr/local/bin/runc-rootless --default-runtime=rootless"
}

@test "the inner dockerd keeps its default runtime under rootful Docker" {
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  run source_entrypoint
  assert_success
  assert_output --partial "nohup dockerd"
  refute_output --partial "runtime"
}

@test "pid files left by a previous start are removed before dockerd starts" {
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  printf '#!/bin/sh\nexit 1\n' >"${BATS_TEST_TMPDIR}/bin/pgrep"
  chmod +x "${BATS_TEST_TMPDIR}/bin/pgrep"
  run source_entrypoint
  assert_success
  assert_line --index 0 "sudo rm -f /var/run/docker.pid /var/run/docker/containerd/containerd.pid"
  assert_line --index 1 --partial "nohup dockerd"
}

@test "the pid file of a running dockerd is kept" {
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  printf '#!/bin/sh\necho 42\n' >"${BATS_TEST_TMPDIR}/bin/pgrep"
  chmod +x "${BATS_TEST_TMPDIR}/bin/pgrep"
  run source_entrypoint
  assert_success
  refute_output --partial "docker.pid"
}

@test "docker-data refuses a ready daemon using the wrong driver" {
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  cat >"${BATS_TEST_TMPDIR}/bin/sudo" <<'STUB'
#!/bin/sh
if [ "$1" = /usr/local/bin/docker-data ]; then sleep 1; fi
if [ "$1" = touch ]; then echo ready; fi
STUB
  printf '#!/bin/sh\necho "vfs /var/lib/docker"\n' >"${BATS_TEST_TMPDIR}/bin/docker"
  chmod +x "${BATS_TEST_TMPDIR}/bin/"*
  unset DOCKER_HOST
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run bash -euo pipefail -c 'source /entrypoint.sh /usr/local/bin/docker-data ai-agent-default'
  assert_failure
  assert_output --partial "expected overlay2 /var/lib/docker, got vfs /var/lib/docker"
  refute_output --partial ready
}
