#!/usr/bin/env bats

setup() { load "${BATS_TEST_DIRNAME}/test_helper"; }

# -------------------- AI tools --------------------
@test "claude command is available"    { run which claude;   assert_success; }
@test "agy command is available"       { run /usr/local/bin/agy --version; assert_success; assert_output --partial "1.6.2"; }
@test "agy does not update itself"      { assert_equal "${AGY_CLI_DISABLE_AUTO_UPDATE:-}" "1"; }
@test "codex command is available"     { run which codex;    assert_success; }
@test "codex does not start the daemon whose state is shared with the host" {
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}/.codex"
  printf '[features]\nhooks = true\n' >"${HOME}/.codex/config.toml"
  run /usr/local/bin/codex features list
  assert_success
  assert_line --regexp '^daemon_auto_start +[a-z ]+ +false$'
}
@test "the user's codex settings win over the image's" {
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}/.codex"
  printf '[features]\ndaemon_auto_start = true\n' >"${HOME}/.codex/config.toml"
  run /usr/local/bin/codex features list
  assert_success
  assert_line --regexp '^daemon_auto_start +[a-z ]+ +true$'
}
@test "codex does not offer an update" {
  run python3 -c 'import tomllib; print(tomllib.load(open("/etc/codex/config.toml", "rb"))["check_for_update_on_startup"])'
  assert_success
  assert_output "False"
}
@test "gh is available at the pinned version" { run gh --version; assert_success; assert_line --index 0 --partial "gh version 2.108.0"; }
@test "just is available at the pinned version" { run just --version; assert_success; assert_output "just 1.58.0"; }
@test "git uses gh's login for GitHub" {
  export HOME="${BATS_TEST_TMPDIR}/home" GH_TOKEN=token-of-gh
  mkdir -p "${HOME}"
  run git credential fill <<<$'protocol=https\nhost=github.com\n'
  assert_success
  assert_line "password=token-of-gh"
}
@test "the directory above gh's login is writable" { run stat -c %U "${HOME}/.config"; assert_output "$(id -un)"; }
@test "node is available"             { run node --version;  assert_success; }
@test "npm is available"              { run npm --version;   assert_success; }

# -------------------- Dev tools --------------------
@test "git is available"              { run which git;       assert_success; }
@test "python3 is available"          { run which python3;   assert_success; }
@test "make is available"             { run which make;      assert_success; }
@test "cmake is available"            { run which cmake;     assert_success; }
@test "g++ is available"              { run which g++;       assert_success; }
@test "curl is available"             { run which curl;      assert_success; }
@test "wget is available"             { run which wget;      assert_success; }
@test "jq is available"               { run which jq;       assert_success; }
@test "rg (ripgrep) is available"     { run which rg;       assert_success; }
@test "tree is available"             { run which tree;      assert_success; }
@test "bwrap is available"            { run which bwrap;     assert_success; assert_output "/usr/bin/bwrap"; }
@test "ssh is available"              { run which ssh;       assert_success; }
@test "rsync is available"            { run which rsync;     assert_success; }
@test "ip is available"               { run which ip;        assert_success; }
@test "docker is available"           { run which docker;    assert_success; }
@test "gpg is available"              { run which gpg;       assert_success; }

# -------------------- System --------------------
@test "user is not root"              { run id -u; assert_success; refute_output "0"; }
@test "user can sudo"                 { run sudo true; assert_success; }
@test "timezone is Asia/Taipei"       { run cat /etc/timezone; assert_success; assert_output "Asia/Taipei"; }
@test "LANG is en_US.UTF-8"          { assert_equal "${LANG}" "en_US.UTF-8"; }
@test "work directory exists"         { assert [ -d "${HOME}/work" ]; }
@test "work directory is writable"    { run bash -c "touch '${HOME}/work/.smoke_test' && rm '${HOME}/work/.smoke_test'"; assert_success; }
@test "entrypoint.sh exists"         { assert [ -f "/entrypoint.sh" ]; }
@test "encrypt_env.sh is in PATH"    { run which encrypt_env.sh; assert_success; }

# -------------------- Agent: excluded tools --------------------
@test "tmux is NOT installed"         { run which tmux;        assert_failure; }
@test "vim is NOT installed"          { run which vim;         assert_failure; }
@test "fzf is NOT installed"          { run which fzf;         assert_failure; }
@test "terminator is NOT installed"   { run which terminator;  assert_failure; }
@test "gemini is NOT installed"       { run which gemini;      assert_failure; }

@test "the directories above common mounts are writable" {
  for dir in .ssh .cache .local .local/share; do assert [ -w "${HOME}/${dir}" ]; done
}
