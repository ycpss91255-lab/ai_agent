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
  for entry in .claude/projects .claude/settings.json .codex/config.toml .codex/state.sqlite .gemini/GEMINI.md .gemini/antigravity-cli/settings.json; do
    assert_line "./${entry}"
  done
  refute_output --regexp '(\.credentials\.json|auth\.(json|lock).*|oauth-token|-wal|-shm|\./\.gemini/antigravity-cli)($|[[:space:]])'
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
  echo 'model = "x"' >"${HOME}/.codex/config.toml"
  assert_equal "$(cat "${HOST_HOME}/.codex/config.toml")" 'model = "x"'
  rm -r "${HOST_HOME}/.claude/plans" "${HOST_HOME}/.codex/state.sqlite"
  run link-host-login
  assert [ ! -L "${HOME}/.codex/state.sqlite" ]
}

@test "settings, memory and history the host does not have yet are created there" {
  rm -r "${HOST_HOME}"/{.claude,.codex,.gemini}
  mkdir "${HOST_HOME}"/{.claude,.codex,.gemini}
  for _ in 1 2; do
    run link-host-login
    assert_success
  done
  assert_equal "$(find "${HOST_HOME}" -type f)" ""
  for file in .claude/{settings.json,CLAUDE.md,history.jsonl,projects/a} .codex/{config.toml,AGENTS.md,history.jsonl,sessions/a} \
    .gemini/{GEMINI.md,antigravity-cli/settings.json,antigravity-cli/history.jsonl,antigravity-cli/conversations/a}; do
    echo new >"${HOME}/${file}"
    assert_equal "$(cat "${HOST_HOME}/${file}")" "new"
  done
  assert_equal "$(stat -c %a "${HOST_HOME}/.claude/projects")" "700"
  echo own >"${HOME}/.codex/auth.json"
  assert [ ! -e "${HOST_HOME}/.codex/auth.json" ]
}

@test "the host's claude.json is copied once and without its account" {
  echo '{"oauthAccount":{"emailAddress":"a@example.com"},"primaryApiKey":"key","projects":{"/w":{}}}' >"${HOST_CLAUDE_JSON}"
  run link-host-login
  assert_success
  assert_equal "$(jq -c . "${HOME}/.claude/.claude.json")" '{"projects":{"/w":{}}}'
  assert_equal "$(stat -c %a "${HOME}/.claude/.claude.json")" "600"
  echo '{"own":1}' >"${HOME}/.claude/.claude.json"
  run link-host-login
  assert_equal "$(cat "${HOME}/.claude/.claude.json")" '{"own":1}'
}

@test "a directory shared with the host is left alone" {
  echo '{"a":1}' >"${HOST_CLAUDE_JSON}"
  ln -s "${HOST_HOME}/.claude" "${HOME}/.claude"
  run link-host-login
  assert_success
  assert [ ! -e "${HOST_HOME}/.claude/.claude.json" ]
  run find "${HOST_HOME}/.claude" -type l
  assert_output ""
  assert [ -L "${HOME}/.codex/config.toml" ]
}

@test "an empty host directory is filled in later" {
  rm -r "${HOST_HOME}"/.gemini/antigravity-cli "${HOST_HOME}"/.codex/*
  run link-host-login
  assert_success
  echo own >"${HOME}/.gemini/antigravity-cli/antigravity-oauth-token"
  touch "${HOST_HOME}"/.gemini/antigravity-cli/{settings.json,antigravity-oauth-token} "${HOST_HOME}/.codex/config.toml"
  run link-host-login
  assert_success
  assert [ -L "${HOME}/.gemini/antigravity-cli/settings.json" ]
  assert [ -L "${HOME}/.codex/config.toml" ]
  assert_equal "$(cat "${HOME}/.gemini/antigravity-cli/antigravity-oauth-token")" "own"
}

@test "files that belong to an account stay apart" {
  touch "${HOST_HOME}"/.claude/{remote-settings.json,policy-limits.json} "${HOST_HOME}/.codex/.credentials.json" \
    "${HOST_HOME}"/.gemini/{oauth_creds.json,google_accounts.json}
  mkdir "${HOST_HOME}/.claude/backups"
  run link-host-login
  assert_success
  for file in .claude/remote-settings.json .claude/policy-limits.json .claude/backups .codex/.credentials.json .gemini/oauth_creds.json .gemini/google_accounts.json; do
    assert [ ! -L "${HOME}/${file}" ]
  done
}

@test "the host's symbolic links work in the container" {
  mkdir -p "${HOST_HOME}/.agents/skills/a" "${HOST_HOME}/.claude/skills" "${HOME}/dotfiles" "${BATS_TEST_TMPDIR}/elsewhere"
  ln -s ../../.agents/skills/a "${HOST_HOME}/.claude/skills/a"
  ln -s ../dotfiles/CLAUDE.md "${HOST_HOME}/.claude/CLAUDE.md"
  ln -s "${BATS_TEST_TMPDIR}/elsewhere" "${HOST_HOME}/.claude/plans"
  ln -s missing "${HOST_HOME}/.claude/broken"
  ln -s ../secret "${HOST_HOME}/.codex/auth.json.lock.old"
  echo memory >"${HOME}/dotfiles/CLAUDE.md"
  for _ in 1 2; do
    run link-host-login
    assert_success
    assert [ -d "${HOME}/.claude/skills/a" ]
    assert_equal "$(cat "${HOME}/.claude/CLAUDE.md")" "memory"
    assert [ -d "${HOME}/.claude/plans" ]
    assert [ ! -L "${HOME}/.codex/auth.json.lock.old" ]
  done
}

@test "CLIs that start at the same time link the same entries and leave nothing else" {
  mkdir "${HOST_HOME}"/.claude/dir-{1..40}
  echo '{"a":1}' >"${HOST_CLAUDE_JSON}"
  run link-host-login
  expected="$(links)"
  for _ in {1..15}; do
    rm -r "${HOME}/.claude" "${HOME}/.codex"
    pids=()
    for _ in {1..8}; do link-host-login & pids+=("$!"); done
    for pid in "${pids[@]}"; do wait "${pid}"; done
    assert_equal "$(links)" "${expected}"
    assert_equal "$(find "${HOME}" -name '.claude.json*' | wc -l)" "1"
  done
  run find "${HOST_HOME}" -type l
  assert_output ""
}

@test "a claude.json that cannot be read stops nothing and leaves nothing" {
  echo '{"a":' >"${HOST_CLAUDE_JSON}"
  run link-host-login
  assert [ -L "${HOME}/.claude/settings.json" ]
  assert_equal "$(find "${HOME}/.claude" -name '.claude.json*')" ""
}

@test "every command in the container sees the linked entries" {
  export AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map"
  echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"
  cd /tmp
  run as-host-user test -L "${HOME}/.codex/config.toml"
  assert_success
}
