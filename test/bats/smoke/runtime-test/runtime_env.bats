#!/usr/bin/env bats

setup() { load "${BATS_TEST_DIRNAME}/test_helper"; }

@test "the three CLIs run" {
  for cli in claude codex agy; do
    run "/usr/local/bin/${cli}" --version
    assert_success
  done
}

@test "the agents' tools are installed" {
  for tool in pgrep gh just git ssh rsync jq curl rg bwrap gpg python3 node ccstatusline docker dockerd iptables as-host-user seed-claude-json with-host-codex findmnt mountpoint runc-rootless encrypt_env.sh; do
    PATH="${PATH}:/usr/sbin" run command -v "${tool}"
    assert_success
  done
}

@test "the build tools are not installed" {
  for tool in gcc g++ make cmake pip3; do
    run command -v "${tool}"
    assert_failure
  done
}

@test "the CLIs start through as-host-user" {
  for cli in claude codex agy; do
    run command -v "${cli}"
    assert_output "/opt/agent-cli/bin/${cli}"
  done
}

@test "an interactive shell has the host user drop-in" {
  assert_file_exists /etc/agent-cli.bashrc
  run grep -Fx ". /etc/agent-cli.bashrc" /etc/bash.bashrc
  assert_success
}

@test "user is not root and can sudo" {
  run id -u
  refute_output "0"
  run sudo true
  assert_success
}
