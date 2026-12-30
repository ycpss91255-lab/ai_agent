#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  export AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map"
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}/work/project"
  export HOST_CLAUDE_JSON="${BATS_TEST_TMPDIR}/claude.json"
}

install_pre_hook() {
  repo="${BATS_TEST_TMPDIR}/repo"
  mkdir -p "${repo}/script/hooks/pre"
  cp /lint/hooks/pre/run.sh "${repo}/script/hooks/pre/run.sh"
}

@test "a command started in ~/work moves to the workspace's host path" {
  export WS_PATH="${BATS_TEST_TMPDIR}/ws"
  mkdir -p "${WS_PATH}/project"
  cd "${HOME}/work/project"
  run as-host-user pwd
  assert_success
  assert_output "${WS_PATH}/project"
}

@test "a command started outside ~/work stays where it is" {
  export WS_PATH="${BATS_TEST_TMPDIR}/ws"
  mkdir -p "${WS_PATH}"
  cd /tmp
  run as-host-user pwd
  assert_success
  assert_output "/tmp"
}

@test "the host's claude.json is copied in with mode 0600" {
  echo '{"from":"host"}' >"${HOST_CLAUDE_JSON}"
  run as-host-user true
  assert_success
  assert_equal "$(cat "${HOME}/.claude.json")" '{"from":"host"}'
  assert_equal "$(stat -c %a "${HOME}/.claude.json")" "600"
}

@test "an existing claude.json in the container is kept" {
  echo '{"from":"host"}' >"${HOST_CLAUDE_JSON}"
  echo '{"from":"container"}' >"${HOME}/.claude.json"
  run as-host-user true
  assert_success
  assert_equal "$(cat "${HOME}/.claude.json")" '{"from":"container"}'
}

@test "the pre-run hook creates the shared directories and the snapshot" {
  install_pre_hook
  echo '{"from":"host"}' >"${HOME}/.claude.json"
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  for dir in .claude .codex .gemini .agents; do
    assert [ -d "${HOME}/${dir}" ]
  done
  assert_equal "$(cat "${repo}/data/host-claude/claude.json")" '{"from":"host"}'
  assert_equal "$(stat -c %a "${repo}/data/host-claude")" "700"
  assert_equal "$(stat -c %a "${repo}/data/host-claude/claude.json")" "600"
}

@test "the pre-run hook succeeds when the host has no claude.json" {
  install_pre_hook
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  assert [ -d "${repo}/data/host-claude" ]
  assert [ ! -e "${repo}/data/host-claude/claude.json" ]
}
