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
  assert_output '{"command":["sleep","infinity"],"volumes":[],"environment":{}}'
}

@test "a socket directory of somebody else is not mounted" {
  mkdir -p "${repo}/data" "${HOME}/run"
  touch "${repo}/data/sessions"
  sudo install -d -m 0777 -o 12345 "${HOME}/run/cc-socks"
  XDG_RUNTIME_DIR="${HOME}/run" run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  assert_output --partial "${HOME}/run/cc-socks"
  run jq -c .services.devel "${repo}/compose.host.yaml"
  assert_output '{"command":["sleep","infinity"],"volumes":[],"environment":{}}'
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

@test "the chosen directories are mounted, read-only if asked" {
  mkdir -p "${repo}/data" "${BATS_TEST_TMPDIR}/a b" "${HOME}/.config/ccstatusline"
  printf '%s\t%s\t%s\n' rw "${BATS_TEST_TMPDIR}/a b" "/x/a b" ro "${HOME}/.config/ccstatusline" /home/me/.config/ccstatusline >"${repo}/data/mounts"
  run mounts
  assert_success
  assert_line "${BATS_TEST_TMPDIR}/a b /x/a b"
  assert_equal "$(jq -c '[.services.devel.volumes[] | [.target, .read_only]]' "${repo}/compose.host.yaml")" \
    '[["/home/me/.config/ccstatusline",true],["/x/a b",null]]'
}

@test "a chosen directory that is gone stops the start and is not created" {
  mkdir -p "${repo}/data"
  printf 'rw\t%s\t/x\n' "${BATS_TEST_TMPDIR}/gone" >"${repo}/data/mounts"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "just setup mount ${BATS_TEST_TMPDIR}/gone off"
  assert [ ! -e "${BATS_TEST_TMPDIR}/gone" ]
}

home_checkout() {
  mkdir -p "${repo}/data/login" "${HOME}/.claude" "${HOME}/.codex" "${BATS_TEST_TMPDIR}/ws"
  printf 'USER_NAME=me\nWS_PATH=%s\n' "${BATS_TEST_TMPDIR}/ws" >"${repo}/.env.generated"
  touch "${repo}/data/home"
  cat >"${repo}/compose.yaml" <<'YAML'
services:
  devel:
    ports:
      - 1:2
    volumes:
      - ${WS_PATH}:/home/${USER_NAME}/work
      - ${WS_PATH}:${WS_PATH}
      - ${HOME}/.claude:/home/${USER_NAME}/.claude
      - ${HOME}/.codex:/home/${USER_NAME}/.codex
      - ./data/host-claude:/run/host-claude:ro
    logging:
      driver: json-file

  test:
    volumes:
      - /other:/other
YAML
}

host_volumes() { sed 's/"volumes": !override /"volumes": /' "${repo}/compose.host.yaml" | jq -c "$1"; }

@test "the whole home is mounted under the agent directories and without ~/work" {
  home_checkout
  echo codex >"${repo}/data/login/enabled"
  before="$(cd "${HOME}" && find . | LC_ALL=C sort)"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  assert grep -Fq '"volumes": !override [' "${repo}/compose.host.yaml"
  assert_equal "$(host_volumes '[.services.devel.volumes[] | if type == "string" then . else .target end | select(startswith("/home/me/.codex/") | not)]')" \
    '["${WS_PATH}:${WS_PATH}","${HOME}/.claude:/home/${USER_NAME}/.claude","./data/host-claude:/run/host-claude:ro","/home/me","/run/host-home/.codex","/home/me/.codex"]'
  assert_equal "$(host_volumes .services.devel.working_dir)" '"${WS_PATH}"'
  assert_equal "$(host_volumes .services.devel.environment.DOCKER_CONFIG)" '"/tmp/.docker"'
  assert_equal "$(cd "${HOME}" && find . -not -path './.codex/*' | LC_ALL=C sort)" "${before}"
}

@test "git finds the image's gh when the home is mounted" {
  home_checkout
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  printf '[credential "https://github.com"]\n\thelper =\n\thelper = !/opt/brew/bin/gh auth git-credential\n' >"${HOME}/.gitconfig"
  mapfile -t variables < <(host_volumes .services.devel.environment | jq -r 'to_entries[] | select(.key | startswith("GIT_")) | "\(.key)=\(.value)"')
  GH_TOKEN=token-of-gh run env "${variables[@]}" git credential fill <<<$'protocol=https\nhost=github.com\n'
  assert_success
  assert_line "password=token-of-gh"
}

@test "nothing is created in the home for a mount inside it" {
  home_checkout
  mkdir -p "${BATS_TEST_TMPDIR}/extra"
  printf 'rw\t%s\t/home/me/extra\n' "${BATS_TEST_TMPDIR}/extra" >"${repo}/data/mounts"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "${HOME}/extra does not exist"
  mkdir "${HOME}/extra"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
}

default_mounts() {
  mkdir -p "${BATS_TEST_TMPDIR}/ws" "${HOME}/.config/gh" "${repo}/data"
  printf 'USER_NAME=me\nWS_PATH=%s\n' "${BATS_TEST_TMPDIR}/ws" >"${repo}/.env.generated"
  cat >"${repo}/compose.yaml" <<'YAML'
services:
  devel:
    volumes:
      - ${WS_PATH}:/home/${USER_NAME}/work
      - ${WS_PATH}:${WS_PATH}
      - ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh
      - ./data/host-claude:/run/host-claude:ro
    logging:
      driver: json-file
YAML
}

choose() { printf 'rw\t%s\t%s\n' "$@" >"${repo}/data/mounts"; }

@test "nothing is created in a mounted directory for a mount inside it" {
  default_mounts
  ro="${BATS_TEST_TMPDIR}/ro" dots="${BATS_TEST_TMPDIR}/dots" ws="${BATS_TEST_TMPDIR}/ws"
  mkdir "${ro}" "${dots}"
  for mounts in "${dots} /home/me/.config ${dots}/gh" "${ro} ${ws}/newdir/deep ${ws}/newdir/deep" "${ro} /home/me/work/new ${ws}/new"; do
    read -r source target missing <<<"${mounts}"
    choose "${source}" "${target}"
    run bash "${repo}/script/local/run/host_mounts.sh"
    assert_failure
    assert_output --partial "${missing} does not exist"
    assert [ ! -e "${missing}" ]
  done
  assert_equal "$(ls -A "${ws}" "${dots}" | grep -v ':$')" ""
  choose "${dots}" /data "${ro}" /data/inner
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "${dots}/inner does not exist"
  mkdir "${dots}/inner" "${dots}/gh"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  choose "${dots}" /home/me/.config
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
}

@test "a symlink in a mounted directory is followed as in the container" {
  default_mounts
  ro="${BATS_TEST_TMPDIR}/ro" docs="${BATS_TEST_TMPDIR}/docs"
  mkdir -p "${ro}" "${docs}/real/inner"
  ln -s real "${docs}/relative"
  ln -s /data/real "${docs}/absolute"
  ln -s "${docs}" "${docs}/outside"
  ln -s /data/none "${docs}/dangling"
  ln -s loop "${docs}/loop"
  for target in relative/inner absolute/inner outside/new; do
    choose "${docs}" /data "${ro}" "/data/${target}"
    run bash "${repo}/script/local/run/host_mounts.sh"
    assert_success
  done
  for target in relative/new:real/new absolute/new:real/new dangling/new:none/new loop/new:loop/new; do
    choose "${docs}" /data "${ro}" "/data/${target%:*}"
    run bash "${repo}/script/local/run/host_mounts.sh"
    assert_failure
    assert_output --partial "${docs}/${target#*:} does not exist"
  done
}

@test "the command that removes a mount is quoted" {
  mkdir -p "${repo}/data"
  choose "${BATS_TEST_TMPDIR}/a b" /x
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "just setup mount ${BATS_TEST_TMPDIR}/a\\ b off"
}

@test "a mount that is refused comes with the commands that help" {
  default_mounts
  ws="${BATS_TEST_TMPDIR}/ws" dots="${BATS_TEST_TMPDIR}/my dots"
  mkdir "${dots}"
  sed -i 's#^      - ${WS_PATH}:${WS_PATH}$#      - ${WS_PATH}:/home/${USER_NAME}#' "${repo}/compose.yaml"
  rm -f "${repo}/data/mounts"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "'mkdir -p ${ws}/work'"
  refute_output --partial "off"
  refute_output --partial "remove"
  mkdir -p "${ws}/work" "${ws}/.config/gh"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  choose "${dots}" /home/me/.config
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "'mkdir -p ${BATS_TEST_TMPDIR}/my\\ dots/gh'"
  assert_output --partial "'just setup mount /home/me/.config off'"
  choose "${dots}" "/home/me/a b"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial "'mkdir -p ${ws}/a\\ b'"
  assert_output --partial "'just setup mount /home/me/a\\ b off'"
}

@test "a separate login works with the home, and a chosen directory wins inside it" {
  home_checkout
  mkdir -p "${HOME}/.gemini" "${HOME}/.claude/with space" "${BATS_TEST_TMPDIR}/skills"
  printf 'agy\nclaude\ncodex\n' >"${repo}/data/login/enabled"
  choose "${BATS_TEST_TMPDIR}/skills" /home/me/.claude/skills
  for _ in 1 2; do
    run bash "${repo}/script/local/run/host_mounts.sh"
    assert_success
    refute_output
  done
  run host_volumes '.services.devel.volumes[] | objects | [.source, .target]'
  assert_line "[\"${HOME}\",\"/home/me\"]"
  for dir in ".claude/projects" ".claude/with space" .codex/sessions .gemini/antigravity-cli/conversations; do
    assert_line "[\"${HOME}/${dir}\",\"/home/me/${dir}\"]"
  done
  assert_line "[\"${repo}/data/login/claude\",\"/home/me/.claude\"]"
  assert_line "[\"${BATS_TEST_TMPDIR}/skills\",\"/home/me/.claude/skills\"]"
  refute_line "[\"${HOME}/.claude/skills\",\"/home/me/.claude/skills\"]"
}

docker_data() {
  printf '#!/bin/sh\ncat compose.yaml\n' >"${repo}/script/local/run/compose.sh"
  touch "${repo}/compose.yaml"
  bash "${repo}/script/local/setup/docker-data.sh" "$@"
}

@test "docker-data mounts a dedicated directory and off keeps it" {
  mkdir "${HOME}/disk one"
  run docker_data "${HOME}/disk one"
  assert_success
  run mounts
  assert_success
  assert_line "${HOME}/disk one/ai-agent-default /var/lib/docker"
  run docker_data off
  assert_success
  run mounts
  refute_output --partial /var/lib/docker
  assert [ -d "${HOME}/disk one/ai-agent-default" ]
}

@test "docker-data refuses an unrelated directory or a lost marker" {
  mkdir "${HOME}/ai-agent-default"
  touch "${HOME}/ai-agent-default/keep"
  run docker_data "${HOME}"
  assert_failure
  assert_output --partial ai-agent-default
  mv "${HOME}/ai-agent-default" "${HOME}/saved"
  docker_data "${HOME}"
  mv "${HOME}/ai-agent-default" "${HOME}/original"
  mv "${HOME}/saved" "${HOME}/ai-agent-default"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  run docker_data clean
  assert_failure
  assert [ -f "${HOME}/ai-agent-default/keep" ]
}

@test "docker-data distinguishes the container Docker host from the outer socket" {
  export DOCKER_HOST=unix:///run/user/1000/docker.sock
  docker_data "${HOME}"
  run mounts
  assert_line "${HOME}/ai-agent-default /var/lib/docker"
  printf 'services:\n  devel:\n    environment:\n      DOCKER_HOST: unix:///run/host.sock\n' >"${repo}/compose.yaml"
  run mounts
  assert_success
  refute_output --partial /var/lib/docker
}

@test "docker-data rejects a network filesystem before starting Docker" {
  docker_data "${HOME}"
  mkdir "${HOME}/bin"
  printf '#!/bin/sh\necho nfs4\n' >"${HOME}/bin/findmnt"
  chmod +x "${HOME}/bin/findmnt"
  PATH="${HOME}/bin:${PATH}" run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial nfs4
  assert_output --partial overlay2
}

@test "an empty Docker host keeps the Docker data mount" {
  docker_data "${HOME}"
  printf '      DOCKER_HOST: ""\n' >"${repo}/compose.yaml"
  run mounts
  assert_success
  assert_line "${HOME}/ai-agent-default /var/lib/docker"
}

@test "an external Docker host explains the skipped mount on stderr" {
  docker_data "${HOME}"
  printf '      DOCKER_HOST: unix:///run/host.sock\n' >"${repo}/compose.yaml"
  run --separate-stderr bash "${repo}/script/local/run/host_mounts.sh"
  assert_success
  assert_output ""
  assert_equal "${#stderr_lines[@]}" 1
  [[ "${stderr}" == *DOCKER_HOST*docker-data* ]]
}

@test "clean rejects an unselected parent and a symlink before calling Docker" {
  mkdir "${HOME}/other" "${HOME}/bin"
  printf '#!/bin/sh\ntouch "$HOME/called"\n' >"${HOME}/bin/docker"
  chmod +x "${HOME}/bin/docker"
  PATH="${HOME}/bin:${PATH}"
  docker_data "${HOME}/other"
  touch "${HOME}/other/ai-agent-default/keep"
  docker_data "${HOME}"
  run docker_data clean "${HOME}/other"
  assert_failure
  assert [ -f "${HOME}/other/ai-agent-default/keep" ]
  mv "${HOME}/ai-agent-default" "${HOME}/saved"
  ln -s other/ai-agent-default "${HOME}/ai-agent-default"
  run docker_data clean "${HOME}"
  assert_failure
  assert [ -f "${HOME}/other/ai-agent-default/keep" ]
  assert [ ! -e "${HOME}/called" ]
}

@test "one directory explains a workspace hidden by the private home" {
  mkdir -p "${HOME}/.ai-agent-one-directory" "${repo}/data"
  touch "${repo}/data/home"
  echo WS_PATH=/home/me/one/home/ws >>"${repo}/.env.generated"
  printf '  devel:\n    volumes:\n      - ${WS_PATH}:${WS_PATH}\n' >"${repo}/compose.yaml"
  run bash "${repo}/script/local/run/host_mounts.sh"
  assert_failure
  assert_output --partial 'just setup home off'
  refute_output --partial 'mkdir'
}
