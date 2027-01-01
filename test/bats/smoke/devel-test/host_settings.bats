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

@test "the host's gitconfig is copied in and an existing one is kept" {
  export HOST_GITCONFIG="${BATS_TEST_TMPDIR}/gitconfig"
  echo '[user] name = host' >"${HOST_GITCONFIG}"
  run as-host-user git config --global user.name
  assert_success
  assert_output "host"
  git config --global user.name container
  run as-host-user git config --global user.name
  assert_output "container"
}

@test "the copied gitconfig uses the image's gh" {
  export HOST_GITCONFIG="${BATS_TEST_TMPDIR}/gitconfig" GH_TOKEN=token-of-gh
  printf '[credential "https://github.com"]\n\thelper =\n\thelper = !/opt/brew/bin/gh auth git-credential\n' >"${HOST_GITCONFIG}"
  run as-host-user git credential fill <<<$'protocol=https\nhost=github.com\n'
  assert_success
  assert_line "password=token-of-gh"
  run cat "${HOST_GITCONFIG}"
  assert_output --partial "/opt/brew/bin/gh"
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
  echo '[user] name = host' >"${HOME}/.gitconfig"
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  for dir in .claude .codex .gemini .agents .config/gh; do
    assert [ -d "${HOME}/${dir}" ]
  done
  assert_equal "$(cat "${repo}/data/host-claude/claude.json")" '{"from":"host"}'
  assert_equal "$(stat -c %a "${repo}/data/host-claude")" "700"
  assert_equal "$(stat -c %a "${repo}/data/host-claude/claude.json")" "600"
  assert_equal "$(cat "${repo}/data/host-claude/gitconfig")" '[user] name = host'
  assert_equal "$(stat -c %a "${repo}/data/host-claude/gitconfig")" "600"
}

@test "the pre-run hook succeeds when the host has no claude.json" {
  install_pre_hook
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  assert [ -d "${repo}/data/host-claude" ]
  assert [ ! -e "${repo}/data/host-claude/claude.json" ]
}

@test "the pre-run hook drops a snapshot the host no longer has" {
  install_pre_hook
  mkdir -p "${repo}/data/host-claude"
  echo '{"from":"old host"}' >"${repo}/data/host-claude/claude.json"
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  assert [ ! -e "${repo}/data/host-claude/claude.json" ]
}

@test "the pre-run hook leaves an empty host home empty with separate memory" {
  install_pre_hook
  export HOME="${BATS_TEST_TMPDIR}/empty"
  mkdir "${HOME}"
  printf '[[volumes]]\nsource = "./data/memory/host-claude"\n' >"${repo}/setup.local.toml"
  run bash "${repo}/script/hooks/pre/run.sh" just-run
  assert_success
  assert_equal "$(find "${HOME}" -mindepth 1)" ""
}

@test "the pre-run hook accepts a read-only host home for a separate profile" {
  install_pre_hook
  export AI_AGENT_PROFILE=abc
  mkdir -p "${repo}/data/profile/abc"
  printf '[[volumes]]\nsource = "./data/profile/abc/memory/host-claude"\n' >"${repo}/data/profile/abc/setup.local.toml"
  chmod 0500 "${HOME}"
  run bash "${repo}/script/hooks/pre/run.sh" just-run
  chmod 0700 "${HOME}"
  assert_success
}

check_separate_home() {
  install_pre_hook
  local root="$1" conf="$2"
  mkdir -p "${repo}/${root}"
  touch "${repo}/${root}/home"
  printf '[[volumes]]\nsource = "./%s/memory/host-claude"\n' "${root}" >"${repo}/${conf}"
  echo '{}' >"${HOME}/.claude.json"
  run bash "${repo}/script/hooks/pre/run.sh" just-run
  assert_success
  for dir in .claude .codex .gemini .agents .config/gh; do
    assert [ -d "${HOME}/${dir}" ]
  done
  assert [ ! -e "${repo}/${root}/host-claude/claude.json" ]
}

@test "the pre-run hook creates mount points for separate memory with the home mounted" {
  check_separate_home data setup.local.toml
}

@test "the pre-run hook creates mount points for a separate profile with its home mounted" {
  export AI_AGENT_PROFILE=abc
  check_separate_home data/profile/abc data/profile/abc/setup.local.toml
}

@test "the pre-run hook creates the shared directories with separate logins" {
  install_pre_hook
  mkdir -p "${repo}/data/login"
  echo codex >"${repo}/data/login/enabled"
  run bash "${repo}/script/hooks/pre/run.sh" just-run
  assert_success
  for dir in .claude .codex .gemini .agents .config/gh; do
    assert [ -d "${HOME}/${dir}" ]
  done
}

@test "the pre-run hook keeps no snapshot when the memory is separate" {
  install_pre_hook
  mkdir -p "${repo}/data/host-claude"
  echo '{"from":"host"}' | tee "${HOME}/.claude.json" >"${repo}/data/host-claude/claude.json"
  printf '[[volumes]]\nsource = "./data/memory/host-claude"\n' >"${repo}/setup.local.toml"
  echo '[user] name = host' | tee "${HOME}/.gitconfig" >"${repo}/data/host-claude/gitconfig"
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  assert [ ! -e "${repo}/data/host-claude/claude.json" ]
  assert [ ! -e "${repo}/data/host-claude/gitconfig" ]
}

@test "the host's claude.json is copied in under rootless Docker" {
  echo "0 1000 1" >"${AS_HOST_USER_UID_MAP}"
  mkdir -p "${BATS_TEST_TMPDIR}/bin"
  cat >"${BATS_TEST_TMPDIR}/bin/sudo" <<'STUB'
#!/bin/bash
[[ "$1" == -E ]] || exit 0
while [[ "$1" != -- ]]; do shift; done
shift
exec "$@"
STUB
  chmod +x "${BATS_TEST_TMPDIR}/bin/sudo"
  echo '{"from":"host"}' >"${HOST_CLAUDE_JSON}"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run as-host-user echo done
  assert_success
  assert_output "done"
  assert_equal "$(cat "${HOME}/.claude.json")" '{"from":"host"}'
}

@test "nothing in a mounted home is copied, chowned or taken for the workspace" {
  mkdir -p "${BATS_TEST_TMPDIR}/bin" "${BATS_TEST_TMPDIR}/ws/project"
  printf '#!/bin/sh\n[ "$*" = "-q ${HOME}" ]\n' >"${BATS_TEST_TMPDIR}/bin/mountpoint"
  cat >"${BATS_TEST_TMPDIR}/bin/sudo" <<'STUB'
#!/bin/bash
echo "sudo $1" >>"${CALLS}"
[[ "$1" == -E ]] || exit 0
while [[ "$1" != -- ]]; do shift; done
shift
exec "$@"
STUB
  chmod +x "${BATS_TEST_TMPDIR}"/bin/*
  export CALLS="${BATS_TEST_TMPDIR}/calls" WS_PATH="${BATS_TEST_TMPDIR}/ws" HOST_GITCONFIG="${BATS_TEST_TMPDIR}/gitconfig"
  echo '{"from":"host"}' >"${HOST_CLAUDE_JSON}"
  echo '[user] name = host' >"${HOST_GITCONFIG}"
  cd "${HOME}/work/project"
  for map in "0 0 4294967295" "0 1000 1"; do
    echo "${map}" >"${AS_HOST_USER_UID_MAP}"
    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run as-host-user pwd
    assert_success
    assert_output "${HOME}/work/project"
  done
  assert_equal "$(cat "${CALLS}")" "sudo -E"
  assert_equal "$(cd "${HOME}" && find . | LC_ALL=C sort)" $'.\n./work\n./work/project'
}

@test "a command in ~/work still moves when the workspace is the home" {
  mkdir -p "${BATS_TEST_TMPDIR}/bin" "${BATS_TEST_TMPDIR}/outer/ws/project"
  printf '#!/bin/sh\nexit 0\n' >"${BATS_TEST_TMPDIR}/bin/mountpoint"
  cat >"${BATS_TEST_TMPDIR}/bin/sudo" <<'STUB'
#!/bin/bash
chmod 700 "${WS_PATH%/*}"
while [[ "$1" != -- ]]; do shift; done
shift
exec "$@"
STUB
  chmod +x "${BATS_TEST_TMPDIR}"/bin/*
  rm -r "${HOME}/work"
  ln -s "${BATS_TEST_TMPDIR}/outer/ws" "${HOME}/work"
  export WS_PATH="${BATS_TEST_TMPDIR}/outer/ws"
  cd "${HOME}/work/project"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run as-host-user printenv PWD
  assert_success
  assert_output "${WS_PATH}/project"
  echo "0 1000 1" >"${AS_HOST_USER_UID_MAP}"
  chmod 000 "${WS_PATH%/*}"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run as-host-user printenv PWD
  chmod 700 "${WS_PATH%/*}"
  assert_success
  assert_output "${WS_PATH}/project"
}

@test "a late first start cannot overwrite another CLI's settings" {
  export HOST_GITCONFIG="${BATS_TEST_TMPDIR}/gitconfig"
  echo '[user] name = host' >"${HOST_GITCONFIG}"
  echo '{"from":"host"}' >"${HOST_CLAUDE_JSON}"
  mkdir "${BATS_TEST_TMPDIR}/bin"
  cat >"${BATS_TEST_TMPDIR}/bin/install" <<'STUB'
#!/bin/bash
case "$3" in
  "${HOST_CLAUDE_JSON}") echo '{"from":"cli"}' >"${HOME}/.claude.json" ;;
  "${HOST_GITCONFIG}") echo '[user] name = cli' >"${HOME}/.gitconfig" ;;
esac
exec /usr/bin/install "$@"
STUB
  chmod +x "${BATS_TEST_TMPDIR}/bin/install"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run as-host-user true
  assert_success
  assert_equal "$(cat "${HOME}/.claude.json")" '{"from":"cli"}'
  assert_equal "$(git config --global user.name)" cli
}
