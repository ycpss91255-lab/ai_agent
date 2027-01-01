#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  own="${repo}/data/login"
  export HOME="${BATS_TEST_TMPDIR}/host"
  mkdir -p "${repo}/script" "${own}" "${HOME}"/{.claude/projects,.codex/sessions,.gemini/antigravity-cli/brain,.agents}
  cp -r /lint/local "${repo}/script/local"
  echo "USER_NAME=me" >"${repo}/.env.generated"
  printf 'agy\nclaude\ncodex\n' >"${own}/enabled"
  touch "${HOME}"/.claude/{settings.json,.credentials.json} \
    "${HOME}"/.codex/{config.toml,auth.json,auth.json.lock,auth.lock,state_5.sqlite,state_5.sqlite-wal,state_5.sqlite-shm} \
    "${HOME}"/.gemini/{GEMINI.md,antigravity-cli/settings.json,antigravity-cli/antigravity-oauth-token}
  unset SSH_AUTH_SOCK XDG_RUNTIME_DIR "${!HERDR_@}"
}

start() { bash "${repo}/script/local/run/host_mounts.sh"; }
mounts() { jq -r '.services.devel.volumes[] | "\(.source) \(.target)"' "${repo}/compose.host.yaml"; }
variable() { jq -r --arg name "$1" '.services.devel.environment[$name]' "${repo}/compose.host.yaml"; }

@test "the host's directories are mounted at their own path over a directory with the login" {
  echo claude >"${own}/enabled"
  mkdir "${HOME}/.claude/with space"
  run start
  assert_success
  run mounts
  assert_line "${HOME}/.claude /run/host-home/.claude"
  assert_line "${own}/claude /home/me/.claude"
  assert_line "${HOME}/.claude/projects /home/me/.claude/projects"
  assert_line "${HOME}/.claude/with space /home/me/.claude/with space"
  refute_output --partial ".codex"
  refute_output --partial ".gemini"
  assert [ -d "${own}/claude/with space" ]
  assert_equal "$(stat -c %a "${own}/claude")" "700"
  assert_equal "$(variable CLAUDE_CONFIG_DIR)" "/home/me/.claude"
  assert_equal "$(variable CODEX_SQLITE_HOME)" "null"
}

@test "nothing but the logins is left out" {
  touch "${HOME}"/.claude/{remote-settings.json,policy-limits.json,other} "${HOME}/.codex/.credentials.json" "${HOME}"/.gemini/{oauth_creds.json,google_accounts.json}
  mkdir "${HOME}/.claude/backups" "${HOME}/.codex/any" "${HOME}/.codex/secrets"
  run start
  assert_success
  refute_output
  for file in claude/{.credentials.json,remote-settings.json,policy-limits.json,backups} codex/{auth.json,auth.json.lock,auth.lock,.credentials.json,secrets} \
    gemini/{oauth_creds.json,google_accounts.json,antigravity-cli/antigravity-oauth-token}; do
    assert [ ! -e "${own}/${file}" ]
    assert [ ! -L "${own}/${file}" ]
  done
  for file in claude/settings.json claude/other codex/config.toml gemini/GEMINI.md gemini/antigravity-cli/settings.json; do
    assert_equal "$(readlink "${own}/${file}")" "/run/host-home/.${file}"
  done
  run mounts
  assert_line "${HOME}/.codex/any /home/me/.codex/any"
  assert_line "${HOME}/.gemini/antigravity-cli/brain /home/me/.gemini/antigravity-cli/brain"
  refute_line --partial "/home/me/.claude/backups"
  refute_line --partial "/home/me/.codex/secrets"
  refute_line "${HOME}/.gemini/antigravity-cli /home/me/.gemini/antigravity-cli"
}

@test "every Codex database is the host's, whatever its name" {
  run start
  assert_equal "$(variable CODEX_SQLITE_HOME)" "/run/host-home/.codex"
  run find "${own}/codex" -name '*.sqlite*'
  assert_output ""
}

@test "settings, memory and history the host does not have yet are created there" {
  rm -r "${HOME}"/{.claude,.codex,.gemini}
  mkdir "${HOME}"/{.claude,.codex,.gemini}
  run start
  assert_success
  assert_equal "$(find "${HOME}" -type f)" ""
  for file in claude/{settings.json,CLAUDE.md,history.jsonl} codex/{config.toml,AGENTS.md,history.jsonl} gemini/{GEMINI.md,antigravity-cli/settings.json}; do
    assert_equal "$(readlink "${own}/${file}")" "/run/host-home/.${file}"
  done
  run mounts
  for dir in .claude/projects .codex/sessions .codex/archived_sessions .codex/thread-writer-locks .gemini/antigravity-cli/conversations; do
    assert_line "${HOME}/${dir} /home/me/${dir}"
    assert_equal "$(stat -c %a "${HOME}/${dir}")" "700"
  done
}

@test "a symbolic link of the host stays the same link" {
  mkdir -p "${HOME}/.agents/skills" "${BATS_TEST_TMPDIR}/elsewhere"
  ln -s ../.agents/skills "${HOME}/.claude/skills"
  ln -s "${BATS_TEST_TMPDIR}/elsewhere" "${HOME}/.claude/plans"
  ln -s ../dotfiles/CLAUDE.md "${HOME}/.claude/CLAUDE.md"
  ln -s ../secret "${HOME}/.codex/auth.json.old"
  run start
  assert_success
  assert_equal "$(readlink "${own}/claude/skills")" "../.agents/skills"
  assert_equal "$(readlink "${own}/claude/plans")" "${BATS_TEST_TMPDIR}/elsewhere"
  assert_equal "$(readlink "${own}/claude/CLAUDE.md")" "../dotfiles/CLAUDE.md"
  assert [ ! -L "${own}/codex/auth.json.old" ]
  run mounts
  refute_line --partial "/home/me/.claude/skills"
  rm "${HOME}/.claude/skills"
  mkdir "${HOME}/.claude/skills"
  run start
  assert [ ! -L "${own}/claude/skills" ]
  run mounts
  assert_line "${HOME}/.claude/skills /home/me/.claude/skills"
}

@test "starting again follows the host and keeps the container's files" {
  run start
  echo own >"${own}/codex/auth.json"
  rm "${HOME}/.codex/config.toml" "${HOME}/.gemini/GEMINI.md"
  touch "${HOME}/.codex/new" "${own}/codex/mine"
  mkdir "${HOME}/.codex/new-dir"
  run start
  assert_success
  refute_output
  assert_equal "$(cat "${own}/codex/auth.json")" "own"
  assert [ -e "${own}/codex/mine" ]
  assert [ -L "${own}/codex/new" ]
  run mounts
  assert_line "${HOME}/.codex/new-dir /home/me/.codex/new-dir"
}

@test "an entry that both sides have is reported and not hidden" {
  mkdir -p "${own}"/codex/{notes,tmp,empty} "${HOME}"/.codex/{notes,tmp,empty}
  echo own | tee "${own}/codex/notes/file" "${own}/codex/tmp/file" "${own}/codex/installation_id" >"${own}/codex/config.toml"
  touch "${HOME}/.codex/installation_id"
  mkdir "${own}/codex/sessions"
  touch "${own}/codex/sessions/file"
  run start
  assert_success
  assert_output --partial "both have: config.toml notes sessions. "
  assert_output --partial "data/login/codex"
  assert_equal "$(cat "${own}/codex/config.toml" "${own}/codex/notes/file")" $'own\nown'
  run mounts
  refute_line --partial "/home/me/.codex/notes"
  assert_line "${HOME}/.codex/empty /home/me/.codex/empty"
}

@test "the host's claude.json is copied once and without its account" {
  export HOME="${BATS_TEST_TMPDIR}/home" HOST_HOME="${BATS_TEST_TMPDIR}/host" HOST_CLAUDE_JSON="${BATS_TEST_TMPDIR}/claude.json"
  echo '{"oauthAccount":{"emailAddress":"a@example.com"},"primaryApiKey":"key","projects":{"/w":{}}}' >"${HOST_CLAUDE_JSON}"
  mkdir -p "${HOME}/.claude"
  for _ in {1..8}; do seed-claude-json & done
  wait
  assert_equal "$(jq -c . "${HOME}/.claude/.claude.json")" '{"projects":{"/w":{}}}'
  assert_equal "$(stat -c %a "${HOME}/.claude/.claude.json")" "600"
  assert_equal "$(ls -A "${HOME}/.claude")" ".claude.json"
  echo '{"own":1}' >"${HOME}/.claude/.claude.json"
  run seed-claude-json
  assert_equal "$(cat "${HOME}/.claude/.claude.json")" '{"own":1}'
  rm "${HOME}/.claude/.claude.json"
  echo '{"a":' >"${HOST_CLAUDE_JSON}"
  run seed-claude-json
  assert_equal "$(ls -A "${HOME}/.claude")" ""
  echo '{"a":1}' >"${HOST_CLAUDE_JSON}"
  rm -r "${HOME}/.claude"
  ln -s "${HOST_HOME}/.claude" "${HOME}/.claude"
  run seed-claude-json
  assert_success
  assert [ ! -e "${HOST_HOME}/.claude/.claude.json" ]
}

@test "codex archive runs where a rename between the host's directories works" {
  mkdir -p "${BATS_TEST_TMPDIR}/bin"
  printf '#!/bin/bash\nprintf "[%%s]" "$@"\n' | tee "${BATS_TEST_TMPDIR}/bin/as-host-user" >/dev/null
  chmod +x "${BATS_TEST_TMPDIR}/bin/as-host-user"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
  HOST_HOME="${HOME}" run /opt/agent-cli/bin/codex archive ID
  assert_output "[with-host-codex][archive][ID]"
  HOST_HOME="${HOME}" run /opt/agent-cli/bin/codex exec archive
  assert_output "[/usr/local/bin/codex][exec][archive]"
  HOST_HOME="${BATS_TEST_TMPDIR}/none" run /opt/agent-cli/bin/codex archive ID
  assert_output "[/usr/local/bin/codex][archive][ID]"
}

@test "codex archive sees the host's directory without its login" {
  mkdir -p "${BATS_TEST_TMPDIR}/bin"
  printf '#!/bin/bash\nprintf "[%%s]" "$@"\n' >"${BATS_TEST_TMPDIR}/bin/bwrap"
  chmod +x "${BATS_TEST_TMPDIR}/bin/bwrap"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
  export HOST_HOME="${HOME}" HOME=/home/me
  run with-host-codex archive ID
  assert_output "[--dev-bind][/][/][--bind][${HOST_HOME}/.codex][/home/me/.codex][--ro-bind][/dev/null][/home/me/.codex/auth.json][--][/usr/local/bin/codex][archive][ID]"
  rm "${HOST_HOME}/.codex/auth.json"
  touch "${HOST_HOME}/.codex/.credentials.json"
  mkdir "${HOST_HOME}/.codex/secrets"
  run with-host-codex unarchive ID
  assert_output "[--dev-bind][/][/][--bind][${HOST_HOME}/.codex][/home/me/.codex][--ro-bind][/dev/null][/home/me/.codex/.credentials.json][--tmpfs][/home/me/.codex/secrets][--][/usr/local/bin/codex][unarchive][ID]"
}

@test "messages between sessions use the host's session list even if the login has one" {
  mkdir -p "${own}/claude/sessions" "${HOME}/.claude/sessions" "${HOME}/run"
  touch "${own}/claude/sessions/1.json"
  run start
  run mounts
  refute_line --partial "/home/me/.claude/sessions"
  touch "${repo}/data/sessions"
  XDG_RUNTIME_DIR="${HOME}/run" run start
  assert_success
  refute_output
  run mounts
  assert_line "${HOME}/.claude/sessions /home/me/.claude/sessions"
  assert_line "${HOME}/run/cc-socks ${HOME}/run/cc-socks"
  assert_equal "$(variable XDG_RUNTIME_DIR)" "${HOME}/run"
  assert_equal "$(variable CLAUDE_CONFIG_DIR)" "/home/me/.claude"
  assert [ -e "${own}/claude/sessions/1.json" ]
}
