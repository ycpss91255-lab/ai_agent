#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  export HOME="${BATS_TEST_TMPDIR}/home" HOST_HOME="${BATS_TEST_TMPDIR}/host"
  export HOST_CLAUDE_JSON="${BATS_TEST_TMPDIR}/claude.json"
  mkdir -p "${HOME}" "${HOST_HOME}"/.claude/projects "${HOST_HOME}/.codex" "${HOST_HOME}/.gemini/antigravity-cli"
  touch "${HOST_HOME}"/.claude/{settings.json,.credentials.json} \
    "${HOST_HOME}"/.codex/{config.toml,auth.json,auth.json.lock,auth.lock,state.sqlite,state.sqlite-wal,state.sqlite-shm} \
    "${HOST_HOME}"/.gemini/{GEMINI.md,antigravity-cli/settings.json,antigravity-cli/antigravity-oauth-token}
}

links() { (cd "${HOME}" && find . -type l | LC_ALL=C sort); }

@test "everything but the logins is linked to the host" {
  run link-host-login
  assert_success
  run links
  assert_output "./.claude/projects
./.claude/settings.json
./.codex/config.toml
./.codex/state.sqlite
./.gemini/GEMINI.md
./.gemini/antigravity-cli/settings.json"
  echo '{"a":1}' >"${HOME}/.claude/settings.json"
  assert_equal "$(cat "${HOST_HOME}/.claude/settings.json")" '{"a":1}'
}

@test "only the mounted CLIs are linked" {
  rm -r "${HOST_HOME}/.claude" "${HOST_HOME}/.gemini"
  run link-host-login
  assert_success
  assert [ -L "${HOME}/.codex/config.toml" ]
  assert [ ! -e "${HOME}/.claude" ]
  assert [ ! -e "${HOME}/.gemini" ]
}

@test "linking again adds new entries, drops stale ones and keeps the container's files" {
  run link-host-login
  echo own >"${HOME}/.codex/auth.json"
  mkdir "${HOME}/.claude/plans"
  mkdir "${HOST_HOME}/.claude/plans" "${HOST_HOME}/.claude/skills"
  rm "${HOST_HOME}/.codex/config.toml"
  run link-host-login
  assert_success
  assert_equal "$(cat "${HOME}/.codex/auth.json")" "own"
  assert [ ! -L "${HOME}/.claude/plans" ]
  assert_equal "$(ls -A "${HOME}/.claude/plans")" ""
  assert [ -L "${HOME}/.claude/skills" ]
  assert [ ! -L "${HOME}/.codex/config.toml" ]
}

@test "the host's claude.json is copied once and without its account" {
  echo '{"oauthAccount":{"emailAddress":"a@example.com"},"projects":{"/w":{}}}' >"${HOST_CLAUDE_JSON}"
  run link-host-login
  assert_success
  assert_equal "$(jq -c . "${HOME}/.claude/.claude.json")" '{"projects":{"/w":{}}}'
  assert_equal "$(stat -c %a "${HOME}/.claude/.claude.json")" "600"
  echo '{"own":1}' >"${HOME}/.claude/.claude.json"
  run link-host-login
  assert_equal "$(cat "${HOME}/.claude/.claude.json")" '{"own":1}'
}

@test "every command in the container sees the linked entries" {
  export AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map"
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  cd /tmp
  run as-host-user test -L "${HOME}/.codex/config.toml"
  assert_success
}
