#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  export HOME="${BATS_TEST_TMPDIR}/host"
  mkdir -p "${repo}/script" "${HOME}"
  cp -r /lint/local "${repo}/script/local"
  echo "USER_NAME=me" >"${repo}/.env.generated"
  unset SSH_AUTH_SOCK XDG_RUNTIME_DIR "${!HERDR_@}"
}

mounts() {
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  python3 - "${repo}/${1:-compose.host.yaml}" <<'PY'
import json, sys
for volume in json.load(open(sys.argv[1]))["services"]["devel"]["volumes"]:
    assert volume["type"] == "bind"
    assert volume["bind"] == {"create_host_path": False}
    print(volume["source"], volume["target"], *(["ro"] if volume.get("read_only") else []))
PY
}

agent() { python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$1"; }

@test "nothing is mounted for what the host does not have" {
  SSH_AUTH_SOCK="${BATS_TEST_TMPDIR}/gone" run mounts
  assert_success
  assert_output ""
  assert [ ! -e "${HOME}/.config" ]
}

@test "the host's ssh-agent is mounted at the same path" {
  agent "${BATS_TEST_TMPDIR}/a \$x.sock"
  SSH_AUTH_SOCK="${BATS_TEST_TMPDIR}/a \$x.sock" run mounts
  assert_success
  assert_output "${BATS_TEST_TMPDIR}/a \$\$x.sock ${BATS_TEST_TMPDIR}/a \$\$x.sock"
}

@test "the host's ccstatusline settings are mounted unless the memory is separate" {
  mkdir -p "${HOME}/.config/ccstatusline"
  run mounts
  assert_success
  assert_output "${HOME}/.config/ccstatusline /home/me/.config/ccstatusline"
  printf '[[volumes]]\nsource = "./data/memory/host-claude"\n' >"${repo}/setup.local.toml"
  run mounts
  assert_success
  assert_output ""
}

@test "a profile gets its own list of mounts" {
  mkdir -p "${repo}/data/profile/abc" "${HOME}/.config/ccstatusline"
  echo "USER_NAME=me" >"${repo}/data/profile/abc/.env.generated"
  printf '[[volumes]]\nsource = "./data/profile/abc/memory/host-claude"\n' >"${repo}/data/profile/abc/setup.local.toml"
  AI_AGENT_PROFILE=abc run mounts data/profile/abc/compose.host.yaml
  assert_success
  assert_output ""
  assert [ ! -e "${repo}/compose.host.yaml" ]
}

@test "a separate login gets its own directory over the host's" {
  mkdir -p "${repo}/data/login"
  printf 'claude\nagy\n' >"${repo}/data/login/enabled"
  run mounts
  assert_success
  assert_output "${HOME}/.claude /run/host-home/.claude
${HOME}/.codex /run/host-home/.codex
${HOME}/.gemini /run/host-home/.gemini
${HOME}/.agents /run/host-home/.agents
${repo}/data/login/claude /home/me/.claude
${repo}/data/login/gemini /home/me/.gemini"
  assert_equal "$(stat -c %a "${repo}/data/login/claude")" "700"
  run jq -r .services.devel.environment.CLAUDE_CONFIG_DIR "${repo}/compose.host.yaml"
  assert_output "/home/me/.claude"
  echo codex >"${repo}/data/login/enabled"
  run mounts
  run jq -r .services.devel.environment.CLAUDE_CONFIG_DIR "${repo}/compose.host.yaml"
  assert_output "null"
}

@test "herdr is mounted read-only in a herdr pane once the user turned it on" {
  mkdir "${HOME}/herdr"
  agent "${HOME}/herdr/herdr.sock"
  install -m 0755 /dev/null "${HOME}/bin-herdr"
  export HERDR_ENV=1 HERDR_SOCKET_PATH="${HOME}/herdr/herdr.sock" HERDR_BIN_PATH="${HOME}/bin-herdr"
  run mounts
  assert_success
  assert_output ""
  mkdir -p "${repo}/data"
  touch "${repo}/data/herdr"
  run mounts
  assert_success
  assert_output "${HOME}/herdr ${HOME}/herdr ro
${HOME}/bin-herdr /usr/local/bin/herdr ro"
  HERDR_ENV="" run mounts
  assert_output ""
  rm "${HERDR_SOCKET_PATH}"
  run mounts
  assert_success
  assert_output ""
}

@test "Claude Code's session list and sockets are mounted once the user turned it on" {
  export XDG_RUNTIME_DIR="${HOME}/run/"
  mkdir -p "${HOME}/run" "${repo}/data"
  run mounts
  assert_success
  assert_output ""
  assert [ ! -e "${HOME}/run/cc-socks" ]
  touch "${repo}/data/sessions"
  run mounts
  assert_success
  assert_output "${HOME}/run/cc-socks ${HOME}/run/cc-socks"
  assert_equal "$(stat -c %a "${HOME}/run/cc-socks")" "700"
  run jq -r .services.devel.environment.XDG_RUNTIME_DIR "${repo}/compose.host.yaml"
  assert_output "${HOME}/run/"
  printf '[[volumes]]\nsource = "./data/memory/host-claude"\n' >"${repo}/setup.local.toml"
  run mounts
  assert_success
  assert_output "${HOME}/run/cc-socks ${HOME}/run/cc-socks
${HOME}/.claude/sessions /home/me/.claude/sessions"
  assert_equal "$(stat -c %a "${HOME}/.claude/sessions")" "700"
}

@test "Claude Code's sockets are in /tmp when the host has no runtime directory" {
  mkdir -p "${repo}/data/login"
  touch "${repo}/data/sessions"
  run mounts
  assert_success
  assert_output "/tmp/cc-socks /tmp/cc-socks"
  run jq -c .services.devel.environment "${repo}/compose.host.yaml"
  assert_output "{}"
  echo claude >"${repo}/data/login/enabled"
  XDG_RUNTIME_DIR="${HOME}" run mounts
  assert_success
  run jq -c .services.devel.environment "${repo}/compose.host.yaml"
  assert_output "{\"XDG_RUNTIME_DIR\":\"${HOME}\",\"CLAUDE_CONFIG_DIR\":\"/home/me/.claude\"}"
}

@test "the container starts without Claude Code's sockets when they cannot be shared" {
  mkdir -p "${repo}/data"
  touch "${repo}/data/sessions" "${HOME}/file"
  XDG_RUNTIME_DIR="${HOME}/file" run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  assert_output --partial "${HOME}/file/cc-socks"
  run jq -c .services.devel "${repo}/compose.host.yaml"
  assert_output '{"volumes":[],"environment":{}}'
}

@test "a socket directory of somebody else is not mounted" {
  mkdir -p "${repo}/data" "${HOME}/run"
  touch "${repo}/data/sessions"
  sudo install -d -m 0777 -o 12345 "${HOME}/run/cc-socks"
  XDG_RUNTIME_DIR="${HOME}/run" run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  assert_output --partial "${HOME}/run/cc-socks"
  run jq -c .services.devel "${repo}/compose.host.yaml"
  assert_output '{"volumes":[],"environment":{}}'
}

@test "herdr is not mounted when its socket is directly in a directory others use" {
  mkdir -p "${repo}/data" "${HOME}/run" "${HOME}/herdr"
  touch "${repo}/data/herdr"
  install -m 0755 /dev/null "${HOME}/bin-herdr"
  ln -s "${HOME}" "${BATS_TEST_TMPDIR}/link"
  export HERDR_ENV=1 HERDR_BIN_PATH="${HOME}/bin-herdr" XDG_RUNTIME_DIR="${HOME}/run/"
  for dir in "${HOME}" "${HOME}/run" "${BATS_TEST_TMPDIR}" "${BATS_TEST_TMPDIR}/link" /tmp; do
    agent "${dir}/h.sock"
    HERDR_SOCKET_PATH="${dir}/h.sock" run mounts
    rm "${dir}/h.sock"
    assert_success
    assert_output ""
  done
  agent "${HOME}/herdr/h.sock"
  HERDR_SOCKET_PATH="${HOME}/herdr/h.sock" run mounts
  assert_line --index 0 "${HOME}/herdr ${HOME}/herdr ro"
}
