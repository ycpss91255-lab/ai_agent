#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  export CALLS="${BATS_TEST_TMPDIR}/calls" HOME="${BATS_TEST_TMPDIR}/host"
  export SOCKET="${BATS_TEST_TMPDIR}/docker.sock"
  export ENDPOINT="unix://${SOCKET}"
  mkdir -p "${repo}/script/hooks/pre" "${BATS_TEST_TMPDIR}/bin" "${HOME}"/{.claude,.codex,.gemini,.agents} "${BATS_TEST_TMPDIR}/ws"
  cp -r /lint/local "${repo}/script/local"
  cp /lint/hooks/pre/run.sh "${repo}/script/hooks/pre/run.sh"
  printf 'USER_NAME=me\nWS_PATH=%s\n' "${BATS_TEST_TMPDIR}/ws" >"${repo}/.env.generated"
  printf 'services:\n  devel:\n    volumes:\n      - ${WS_PATH}:${WS_PATH}\n\n' >"${repo}/compose.yaml"
  cat >"${repo}/script/setup.sh" <<'STUB'
#!/bin/bash
if [[ "$1" == show ]]; then
  [[ "$2" == volumes ]] && printf '%s\n' 'mount_1 = ${WS_PATH}:/home/${USER_NAME}/work' 'mount_2 = ${HOME}/.claude:/home/${USER_NAME}/.claude' \
    'mount_3 = ${HOME}/.codex:/home/${USER_NAME}/.codex' 'mount_4 = ${HOME}/.gemini:/home/${USER_NAME}/.gemini' \
    'mount_5 = ${HOME}/.agents:/home/${USER_NAME}/.agents' 'mount_6 = ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh' \
    'mount_7 = ./data/host-claude:/run/host-claude:ro'
  exit 0
fi
printf "[%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"
[[ -z "${SETUP_FAILS:-}" ]]
STUB
  cat >"${BATS_TEST_TMPDIR}/bin/docker" <<'STUB'
#!/bin/bash
case "$1" in
  context) [[ "$2" == inspect ]] && echo "${ENDPOINT}" ;;
  compose) echo "${COMPOSE-5.8.1}" ;;
  info) echo "${SECURITY:-[name=seccomp,profile=builtin]}" ;;
esac
STUB
  chmod +x "${repo}/script/setup.sh" "${BATS_TEST_TMPDIR}/bin/docker"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
  python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "${SOCKET}"
  unset SSH_AUTH_SOCK DOCKER_HOST XDG_RUNTIME_DIR "${!HERDR_@}"
}

mode() { bash "${repo}/script/local/setup/mode.sh" "$@"; }
states() { (cd "${repo}/${1:-data}" && ls -d home herdr mode sessions login/enabled 2>/dev/null | xargs); }
start() { bash "${repo}/script/local/run/host_mounts.sh"; }
service() { sed 's/!override //; s/!reset //g' "${repo}/compose.host.yaml" | jq -c ".services.devel | $1"; }

@test "just setup mode host shares everything but the logins, and can be undone" {
  run mode host
  assert_success
  assert_output --partial "root on the host"
  assert_output --partial "${HOME}"
  assert_output --partial "just docker stop"
  assert_equal "$(states)" "herdr home login/enabled mode sessions"
  assert_equal "$(cat "${repo}/data/login/enabled")" "agy
claude
codex"
  run mode container
  assert_success
  assert_equal "$(states)" ""
}

@test "just setup mode host says what differs under rootless Docker" {
  run mode host
  refute_output --partial "rootless"
  SECURITY='[name=seccomp,profile=builtin name=rootless]' run mode host
  assert_success
  refute_output --partial "root on the host"
  assert_output --partial "127.0.0.1"
  SECURITY='[name=rootless]' run mode host no-network
  refute_output --partial "127.0.0.1"
}

@test "just setup mode container restores the earlier settings" {
  mkdir -p "${repo}/data/login"
  echo codex >"${repo}/data/login/enabled"
  touch "${repo}/data/home"
  run mode host
  assert_success
  assert_equal "$(cat "${repo}/data/login/enabled")" "codex"
  run mode container
  assert_success
  assert_equal "$(states)" "home login/enabled"
  assert_equal "$(cat "${repo}/data/login/enabled")" "codex"
  printf '[[volumes]]\nsource = "./data/memory/host-claude"\n' >"${repo}/setup.local.toml"
  rm "${repo}/data/login/enabled"
  run mode host
  assert_success
  assert_equal "$(wc -l <"${repo}/data/login/enabled")" 3
  run mode container
  assert_success
  assert_equal "$(grep -Fc '[set][--local][volumes.mount_2][./data/memory/claude:' "${CALLS}")" 1
  before="$(states)"
  run mode container
  assert_success
  assert_equal "$(states)" "${before}"
}

@test "changing the options keeps what was turned off" {
  mode host
  rm "${repo}/data/home" "${repo}/data/herdr" "${repo}/data/sessions"
  run mode host no-docker no-network
  assert_success
  refute_output --partial "root on the host"
  assert_equal "$(states)" "login/enabled mode"
  start
  assert_equal "$(service '[.network_mode, .group_add, .volumes[].target] | map(select(. == "host" or . == "/tmp" or type == "array"))')" "[]"
  mode host
  start
  assert_equal "$(service .network_mode)" '"host"'
}

@test "a failing just setup mode host changes nothing" {
  SETUP_FAILS=1 run mode host
  assert_failure
  assert_equal "$(states)" ""
  COMPOSE=2.20.0 run mode host
  assert_failure
  assert_output --partial "2.24.4"
  assert_equal "$(states)" ""
}

@test "just setup mode refuses what it does not know" {
  for arguments in "" "other" "host no-home" "container no-docker"; do
    run mode ${arguments}
    assert_failure 2
    assert_output --partial "usage: just setup mode host [no-network] [no-docker] | container"
  done
  assert [ ! -e "${repo}/data" ]
}

@test "host mode uses the host's network and Docker without privileges" {
  mode host
  run start
  assert_success
  assert_equal "$(service '[.network_mode, .networks, .ports, .privileged, .cap_add, .pid]')" '["host",null,null,false,null,null]'
  assert_equal "$(service .security_opt)" '["seccomp=unconfined","apparmor=unconfined","systempaths=unconfined"]'
  assert_equal "$(service .group_add)" "[\"$(stat -c %g "${SOCKET}")\"]"
  assert_equal "$(service .environment.DOCKER_HOST)" "\"${ENDPOINT}\""
  run service '.volumes[] | select(type == "object") | [.source, .target, .read_only]'
  assert_line "[\"${SOCKET}\",\"${SOCKET}\",null]"
  assert_line '["/tmp","/tmp",null]'
  assert_line "[\"${BATS_TEST_TMPDIR}/bin/docker\",\"/usr/local/bin/docker\",true]"
  assert_line "[\"${HOME}\",\"/home/me\",null]"
}

@test "host mode without Docker gets no socket and no writable /proc/sys" {
  mode host no-docker
  ENDPOINT=tcp://192.0.2.1:2375 run start
  assert_success
  assert_equal "$(service '[.privileged, .group_add, .network_mode]')" '[false,null,"host"]'
  assert_equal "$(service .security_opt)" '["seccomp=unconfined","apparmor=unconfined"]'
  assert_equal "$(service .environment.DOCKER_HOST)" '"unix:///var/run/docker.sock"'
  run service '.volumes[] | select(type == "object") | .target'
  refute_output --partial "docker"
  refute_line '"/tmp"'
}

@test "host mode stops when the Docker is not a local socket" {
  mode host
  for ENDPOINT in tcp://192.0.2.1:2375 "unix://${BATS_TEST_TMPDIR}/gone.sock"; do
    run start
    assert_failure
    assert_output --partial "${ENDPOINT}"
    assert_output --partial "just setup mode host no-docker"
  done
}

@test "host mode uses the host's Docker login unless a helper program keeps it" {
  mode host
  mkdir "${HOME}/.docker"
  echo '{"auths":{}}' >"${HOME}/.docker/config.json"
  start
  assert_equal "$(service .environment.DOCKER_CONFIG)" null
  echo '{"credsStore":"desktop"}' >"${HOME}/.docker/config.json"
  start
  assert_equal "$(service .environment.DOCKER_CONFIG)" '"/var/tmp/.docker"'
}

@test "the original mode sets no network, privileges or Docker" {
  run start
  assert_success
  assert_equal "$(service 'keys')" '["environment","volumes"]'
  assert_equal "$(service '[.environment, .volumes]')" '[{},[]]'
}

@test "a profile has its own mode and herdr setting" {
  profile="${repo}/data/profile/abc"
  mkdir -p "${profile}"
  cp "${repo}/compose.yaml" "${repo}/.env.generated" "${profile}"
  touch "${profile}/setup.local.toml"
  run bash "${repo}/script/local/run/in.sh" abc mode host
  assert_success
  assert_output --partial "just in abc stop"
  assert_equal "$(states)" ""
  assert_equal "$(states data/profile/abc)" "herdr home login/enabled mode sessions"
  AI_AGENT_PROFILE=abc start
  assert grep -Fq '"network_mode":"host"' "${profile}/compose.host.yaml"
  run bash "${repo}/script/local/run/in.sh" abc herdr off
  assert_success
  assert_equal "$(states data/profile/abc)" "home login/enabled mode sessions"
  run bash "${repo}/script/local/run/in.sh" abc sessions off
  assert_success
  assert_equal "$(states data/profile/abc)" "home login/enabled mode"
}

@test "messages between sessions turned on in a profile are for that profile only" {
  mkdir -p "${repo}/data/profile/abc" "${HOME}/run"
  cp "${repo}/compose.yaml" "${repo}/.env.generated" "${repo}/data/profile/abc"
  touch "${repo}/data/profile/abc/sessions"
  export XDG_RUNTIME_DIR="${HOME}/run"
  AI_AGENT_PROFILE=abc start
  start
  assert grep -Fq "${HOME}/run/cc-socks" "${repo}/data/profile/abc/compose.host.yaml"
  refute grep -Fq "${HOME}/run/cc-socks" "${repo}/compose.host.yaml"
}

@test "herdr turned on in a profile is mounted in that profile only" {
  mkdir -p "${repo}/data/profile/abc" "${HOME}/herdr"
  cp "${repo}/compose.yaml" "${repo}/.env.generated" "${repo}/data/profile/abc"
  touch "${repo}/data/profile/abc/herdr"
  python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "${HOME}/herdr/herdr.sock"
  install -m 0755 /dev/null "${HOME}/bin-herdr"
  export HERDR_ENV=1 HERDR_SOCKET_PATH="${HOME}/herdr/herdr.sock" HERDR_BIN_PATH="${HOME}/bin-herdr"
  AI_AGENT_PROFILE=abc start
  start
  assert grep -Fq /usr/local/bin/herdr "${repo}/data/profile/abc/compose.host.yaml"
  refute grep -Fq /usr/local/bin/herdr "${repo}/compose.host.yaml"
}

@test "the container uses the Docker that DOCKER_HOST names instead of its own" {
  printf '#!/bin/sh\necho "sudo $*"\n' >"${BATS_TEST_TMPDIR}/bin/sudo"
  chmod +x "${BATS_TEST_TMPDIR}/bin/sudo"
  PROC_DIR="${BATS_TEST_TMPDIR}" DOCKER_HOST="${ENDPOINT}" run bash -c '. /entrypoint.sh'
  assert_success
  assert_output ""
}

@test "just docker run refuses a checkout in host mode" {
  mkdir -p "${repo}/data"
  touch "${repo}/data/mode"
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_failure
  assert_output --partial "just run"
  run bash "${repo}/script/hooks/pre/run.sh" just-run
  assert_success
}
