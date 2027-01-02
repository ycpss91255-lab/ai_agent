#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="$(checkout one)"
  mkdir -p "${BATS_TEST_TMPDIR}/bin"
  export CALLS="${BATS_TEST_TMPDIR}/calls"
  export RUNNING=""
  unset SSH_AUTH_SOCK "${!HERDR_@}"
  cat >"${BATS_TEST_TMPDIR}/bin/docker" <<'STUB'
#!/bin/bash
[[ "$*" == *"project=me-ai_agent"* && "$*" == *"service=devel"* ]] && echo "${RUNNING}"
exit 0
STUB
  chmod +x "${BATS_TEST_TMPDIR}/bin/docker"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

checkout() {
  local dir="${BATS_TEST_TMPDIR}/$1" name
  mkdir -p "${dir}/script"
  cp -r /lint/local "${dir}/script/local"
  echo "PROJECT_NAME=me-ai_agent" >"${dir}/.env.generated"
  cat >"${dir}/script/setup.sh" <<'STUB'
#!/bin/bash
case "$1" in
  show) echo "mount_1 = ${WORKSPACE:-\${WS_PATH\}}:/home/\${USER_NAME}/work"; exit 0 ;;
  check-drift) exit "${DRIFT:-0}" ;;
esac
echo setup-output
printf "[%s]" setup "$@" >>"${CALLS}"; echo >>"${CALLS}"
STUB
  printf '#!/bin/bash\necho "$1-output"\nprintf "[%%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"\n[[ "$1" != exec ]] || exit "${EXEC_STATUS:-0}"\n' >"${dir}/script/local/run/compose.sh"
  mkdir -p "${dir}/script/hooks/pre"
  printf '#!/bin/bash\n' >"${dir}/script/hooks/pre/run.sh"
  chmod +x "${dir}/script/hooks/pre/run.sh"
  touch "${dir}/setup.toml" "${dir}/compose.yaml"
  touch -d 2099-01-01 "${dir}/.env.generated"
  chmod +x "${dir}"/script/*.sh
  echo "${dir}"
}

run_checkout() {
  cd "${repo}"
  echo "import 'script/local/justfile.local'" >justfile
  export RUNNING=abc123
}

@test "just run executes one command line with container Bash and returns its status" {
  run_checkout
  cat >script/local/run/compose.sh <<'STUB'
#!/bin/bash
[[ "$1 $2 $3 $4 $5" == "exec -T devel as-host-user bash" ]] || exit 99
shift 4
HOME="${BATS_TEST_TMPDIR}/container" exec "$@"
STUB
  mkdir -p "${BATS_TEST_TMPDIR}/container/my project"
  run --separate-stderr just run 'cd ~/"my project" && printf "%s\n" "$PWD" "$(echo two words)"; exit 17' </dev/null
  assert_failure 17
  assert_output "${BATS_TEST_TMPDIR}/container/my project
two words"
  assert_equal "${stderr}" ""
  run just run 'cd ~/missing && echo unreachable' </dev/null
  assert_failure
  assert_output --partial "/container/missing"
  assert_output --partial "just setup mount"
  refute_output --partial unreachable
}

@test "just run keeps terminal options and the original CLI and shell arguments" {
  run_checkout
  run env TERM=xterm COLORTERM=truecolor script -qec 'just run "cd ~/project && claude -r"' /dev/null </dev/null
  assert_success
  run just run claude -p 'a && codex' </dev/null
  assert_success
  run just run shell -c 'echo ok' </dev/null
  assert_success
  run cat "${CALLS}"
  assert_line --partial '[exec][-e][TERM][-e][COLORTERM][devel][as-host-user][bash][-c]'
  assert_line '[exec][-T][devel][claude][-p][a && codex]'
  assert_line '[exec][-T][devel][as-host-user][bash][-c][echo ok]'
}

@test "herdr sees the first CLI command and ignores arguments and quoted text" {
  run_checkout
  cp /lint/local/run/compose.sh script/local/run/compose.sh
  ln -sf /bin/bash "${BATS_TEST_TMPDIR}/bin/docker"
  echo 'echo abc123' >ps
  echo 'head -z -n 1 "/proc/$$/cmdline" | tr -d "\0"' >compose
  mkdir data
  export HERDR_ENV=1 HERDR_SOCKET_PATH=/h/herdr.sock
  run just run 'cd ~/project && claude -r' </dev/null
  assert_output docker
  touch data/herdr
  run just run 'cd ~/project && claude -r' </dev/null
  assert_output claude
  run just run 'echo "hi; claude" && codex resume || agy' </dev/null
  assert_output codex
  run just run 'echo codex;exec /usr/local/bin/agy' </dev/null
  assert_output agy
  run just run 'echo claude "&& codex"; agy-tools' </dev/null
  assert_output docker
}

@test "herdr uses exactly one reporting path for command strings and shell -c" {
  run_checkout
  mkdir data
  touch data/herdr
  export HERDR_ENV=1 HERDR_SOCKET_PATH=/h/herdr.sock HERDR_PANE_ID=w1:p2
  for mode in command shell; do
    args=()
    if [[ "${mode}" == shell ]]; then args=(shell -c); fi
    for cli in claude codex agy; do
      run just run "${args[@]}" "cd ~/project && ${cli}" </dev/null
      assert_success
      run tail -n 1 "${CALLS}"
      assert_output --partial "[--process-name][${cli}]"
      refute_output --partial AI_AGENT_HERDR_SHELL
    done
    run just run "${args[@]}" 'echo "claude"; exec bash' </dev/null
    assert_success
    run tail -n 1 "${CALLS}"
    refute_output --partial '[--process-name]'
    assert_output --partial '[AI_AGENT_HERDR_SHELL=1]'
  done
}

@test "just run starts the container first when it is not running" {
  run bash "${repo}/script/local/run/agent.sh" claude -p "a b" </dev/null
  assert_success
  assert_equal "$(cat "${CALLS}")" "[down]
[up][-d][devel]
[exec][-T][-u][root][devel][timeout][5][sh][-c][until [ -e /run/ai_agent-ready ] || [ -e /var/tmp/ai_agent-ready ]; do sleep 0.05; done]
[exec][-T][devel][claude][-p][a b]"
}

@test "just run asks for a build when the container does not become ready" {
  printf '#!/bin/bash\nprintf "[%%s]" "$1" >>"${CALLS}"\n[[ "$*" != *ai_agent-ready* ]] || exit "${READY_STATUS}"\n' >"${repo}/script/local/run/compose.sh"
  READY_STATUS=124 run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  assert_output ""
  [[ "${stderr}" == *"just docker build"*"just docker stop"* ]]
  assert_equal "$(cat "${CALLS}")" "[down][up][exec][exec]"
  READY_STATUS=0 run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  assert_equal "${stderr}" ""
}

@test "just run gives the gh hint when it starts the container and not when it enters" {
  export HOME="${BATS_TEST_TMPDIR}/host"
  mkdir -p "${HOME}/.config/gh"
  printf 'github.com:\n    users:\n        me:\n    user: me\n' >"${HOME}/.config/gh/hosts.yml"
  run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  assert_output "exec-output"
  [[ "${stderr}" == *"gh auth login --insecure-storage"* ]]
  RUNNING=1 run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  refute_output --partial "insecure-storage"
  printf '#!/bin/bash\nexit 1\n' >"${repo}/script/local/run/gh_login.sh"
  run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
}

@test "just run asks for a build when the image is missing" {
  printf 'DOCKER_HUB_USER=me\nIMAGE_NAME=ai_agent\n' >>"${repo}/.env.generated"
  cat >"${BATS_TEST_TMPDIR}/bin/docker" <<'STUB'
#!/bin/bash
[[ "$*" == "image inspect me/ai_agent:devel" ]] || exit 0
echo "${INSPECT_ERROR}" >&2
exit 1
STUB
  INSPECT_ERROR="Error response from daemon: No such image: me/ai_agent:devel" run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_failure
  assert_output --partial "just docker build"
  assert [ ! -e "${CALLS}" ]
  INSPECT_ERROR="failed to connect to the docker API" run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  refute_output --partial "just docker build"
  assert_equal "$(head -n 1 "${CALLS}")" "[down]"
}

@test "just run asks for a build in a checkout that was never set up" {
  rm "${repo}/.env.generated"
  cat >"${repo}/script/setup.sh" <<'STUB'
#!/bin/bash
[[ "$*" == apply ]] && printf 'DOCKER_HUB_USER=me\nIMAGE_NAME=ai_agent\nPROJECT_NAME=me-ai_agent\n' >.env.generated
STUB
  printf '#!/bin/bash\n[[ "$1" == image ]] || exit 0\necho "No such image: $3" >&2\nexit 1\n' >"${BATS_TEST_TMPDIR}/bin/docker"
  run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_failure
  assert_output --partial "me/ai_agent:devel does not exist; run 'just docker build' first"
  assert [ ! -e "${CALLS}" ]
}

@test "just run enters the running container when its image is gone" {
  printf '#!/bin/bash\n[[ "$1" == image ]] || { echo abc123; exit 0; }\necho "No such image: $3" >&2\nexit 1\n' >"${BATS_TEST_TMPDIR}/bin/docker"
  run bash "${repo}/script/local/run/agent.sh" agy </dev/null
  assert_success
  assert_equal "$(cat "${CALLS}")" "[exec][-T][devel][agy]"
}

@test "just run enters the running container" {
  RUNNING=abc123 run bash "${repo}/script/local/run/agent.sh" agy </dev/null
  assert_success
  assert_equal "$(cat "${CALLS}")" "[exec][-T][devel][agy]"
}

@test "just run passes the host's terminal type and colours on" {
  tty_run() { run env "$@" script -qec "bash ${repo}/script/local/run/agent.sh claude" /dev/null </dev/null; }
  RUNNING=abc123 tty_run TERM=tmux-256color COLORTERM=truecolor
  RUNNING=abc123 tty_run -u COLORTERM TERM=xterm
  RUNNING=abc123 run env TERM=xterm COLORTERM=truecolor bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_equal "$(cat "${CALLS}")" "[exec][-e][TERM][-e][COLORTERM][devel][claude]
[exec][-e][TERM][devel][claude]
[exec][-T][devel][claude]"
}

@test "just run passes the host's ssh-agent on" {
  RUNNING=abc123 SSH_AUTH_SOCK=/run/agent.sock run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_equal "$(cat "${CALLS}")" "[exec][-T][-e][SSH_AUTH_SOCK][devel][claude]"
}

@test "just run passes the pane's herdr variables on once the user turned it on" {
  export RUNNING=abc123 HERDR_ENV=1 HERDR_PANE_ID=w1:p2 HERDR_SOCKET_PATH=/h/herdr.sock HERDR_BIN_PATH=/h/herdr
  run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  mkdir "${repo}/data"
  touch "${repo}/data/herdr"
  run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  run bash "${repo}/script/local/run/agent.sh" as-host-user bash </dev/null
  assert_success
  HERDR_ENV="" run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  assert_equal "$(cat "${CALLS}")" "[exec][-T][devel][claude]
[exec][-T][-u][root][devel][test][-S][/h/herdr.sock]
[--process-name][claude][exec][-T][-e][HERDR_BIN_PATH=/usr/local/bin/herdr][-e][HERDR_ENV][-e][HERDR_PANE_ID][-e][HERDR_SOCKET_PATH][devel][claude]
[exec][-T][-u][root][devel][test][-S][/h/herdr.sock]
[exec][-T][-e][HERDR_BIN_PATH=/usr/local/bin/herdr][-e][HERDR_ENV][-e][HERDR_PANE_ID][-e][HERDR_SOCKET_PATH][-e][AI_AGENT_HERDR_SHELL=1][devel][as-host-user][bash]
[exec][-T][devel][claude]"
}

@test "just run says how to get herdr into a container started without it" {
  printf '#!/bin/bash\nprintf "[%%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"\n[[ "$*" != *" test -S "* ]]\n' >"${repo}/script/local/run/compose.sh"
  mkdir "${repo}/data"
  touch "${repo}/data/herdr"
  RUNNING=abc123 HERDR_ENV=1 HERDR_SOCKET_PATH=/h/herdr.sock run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  assert_output ""
  [[ "${stderr}" == *"herdr"*"just docker stop"* ]]
  assert_equal "$(tail -n 1 "${CALLS}")" "[--process-name][claude][exec][-T][devel][claude]"
}

@test "just run refuses to share a directory that holds more than herdr" {
  mkdir "${repo}/data"
  touch "${repo}/data/herdr"
  RUNNING=abc123 HERDR_ENV=1 HERDR_SOCKET_PATH="/tmp/herdr.sock" run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_success
  [[ "${stderr}" == *"HERDR_SOCKET_PATH"*"/tmp,"* && "${stderr}" != *"just docker stop"* ]]
  assert_equal "$(cat "${CALLS}")" "[--process-name][claude][exec][-T][devel][claude]"
}

@test "herdr sees the CLI's name instead of docker" {
  cp /lint/local/run/compose.sh "${repo}/script/local/run/compose.sh"
  ln -sf /bin/bash "${BATS_TEST_TMPDIR}/bin/docker"
  echo 'echo abc123' >"${repo}/ps"
  echo 'head -z -n 1 "/proc/$$/cmdline" | tr -d "\0"' >"${repo}/compose"
  mkdir "${repo}/data"
  export HERDR_ENV=1 HERDR_SOCKET_PATH=/h/herdr.sock
  PROCESS_NAME=claude run bash "${repo}/script/local/run/agent.sh" codex </dev/null
  assert_output "docker"
  touch "${repo}/data/herdr"
  run bash "${repo}/script/local/run/agent.sh" codex </dev/null
  assert_output "codex"
  run bash "${repo}/script/local/run/agent.sh" as-host-user bash </dev/null
  assert_output "docker"
}

@test "just run refuses to start without the chosen workspace" {
  WORKSPACE="${BATS_TEST_TMPDIR}/gone" run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_failure
  assert_output --partial "${BATS_TEST_TMPDIR}/gone"
  assert_output --partial "just setup workspace"
  assert [ ! -e "${CALLS}" ]
}

@test "just run applies edited settings before it starts the container" {
  DRIFT=1 run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_equal "$(head -n 2 "${CALLS}")" "[setup][apply]
[down]"
}

@test "just run writes compose.yaml again when it is missing" {
  rm "${repo}/compose.yaml"
  run bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_equal "$(head -n 2 "${CALLS}")" "[setup][apply]
[down]"
}

@test "just run returns the CLI's exit code and keeps stdout clean" {
  EXEC_STATUS=7 run --separate-stderr bash "${repo}/script/local/run/agent.sh" codex </dev/null
  assert_failure 7
  assert_output "exec-output"
}

@test "two just run at the same time start the container once" {
  cat >"${BATS_TEST_TMPDIR}/bin/docker" <<'STUB'
#!/bin/bash
cat "${CALLS}.up" 2>/dev/null
exit 0
STUB
  printf '#!/bin/bash\n[[ "$*" != *ai_agent-ready* ]] || exit 0\n[[ "$1" != exec ]] || { echo "[exec]" >>"${CALLS}"; exit; }\n[[ "$1" == up ]] || exit 0\necho run >>"${CALLS}"; sleep 1; echo abc123 >"${CALLS}.up"\n' >"${repo}/script/local/run/compose.sh"
  bash "${repo}/script/local/run/agent.sh" claude </dev/null >/dev/null 2>&1 &
  bash "${repo}/script/local/run/agent.sh" codex </dev/null >/dev/null 2>&1
  wait
  assert_equal "$(grep -c '^run$' "${CALLS}")" "1"
  assert_equal "$(grep -c '^\[exec\]' "${CALLS}")" "2"
}

@test "just setup slug gives each checkout its own image and project name" {
  other="$(checkout two)"
  run bash "${repo}/script/local/setup/slug.sh"
  assert_success
  run bash "${other}/script/local/setup/slug.sh"
  assert_success
  run cat "${CALLS}"
  assert_line --index 0 --regexp '^\[setup\]\[set\]\[--local\]\[image\.rule_1\]\[string:ai_agent-[0-9a-f]{12}\]$'
  assert_line --index 1 --regexp '^\[setup\]\[set\]\[--local\]\[project\.name\]\[ai_agent-[0-9a-f]{12}\]$'
  assert_line --index 2 "[setup][apply]"
  refute [ "${lines[0]}" = "${lines[3]}" ]
  refute [ "${lines[1]}" = "${lines[4]}" ]
}

@test "just setup workspace points the first mount at the directory and keeps the others" {
  mkdir -p "${BATS_TEST_TMPDIR}/projects"
  cat >"${repo}/script/setup.sh" <<'STUB'
#!/bin/bash
if [[ "$1" == show ]]; then
  printf '%s\n' 'mount_1 = ${WS_PATH}:/home/${USER_NAME}/work' 'mount_2 = ${WS_PATH}:${WS_PATH}' 'mount_3 = /data:/data:ro'
  exit 0
fi
printf "[%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"
STUB
  cd "${BATS_TEST_TMPDIR}"
  run bash "${repo}/script/local/setup/workspace.sh" projects
  assert_success
  assert_equal "$(cat "${CALLS}")" "[set][--local][volumes.mount_1][${BATS_TEST_TMPDIR}/projects:/home/\${USER_NAME}/work]
[set][--local][volumes.mount_2][\${WS_PATH}:\${WS_PATH}]
[set][--local][volumes.mount_3][/data:/data:ro]"
  assert_output --partial "just docker stop"
}

@test "just setup workspace leaves the settings alone when the directory is missing" {
  run bash "${repo}/script/local/setup/workspace.sh" "${BATS_TEST_TMPDIR}/missing"
  assert_failure
  assert_output --partial "missing"
  assert [ ! -e "${CALLS}" ]
}

@test "just setup workspace rejects a path base cannot mount" {
  mkdir -p "${BATS_TEST_TMPDIR}/my projects"
  run bash "${repo}/script/local/setup/workspace.sh" "${BATS_TEST_TMPDIR}/my projects"
  assert_failure
  assert_output --partial "spaces or colons"
  assert [ ! -e "${CALLS}" ]
}

memory_checkout() {
  cat >"${repo}/script/setup.sh" <<'STUB'
#!/bin/bash
if [[ "$1" == show ]]; then
  printf '%s\n' 'mount_1 = /projects:/home/${USER_NAME}/work' 'mount_2 = ${HOME}/.claude:/home/${USER_NAME}/.claude' \
    'mount_3 = /data:/data:ro' 'mount_4 = ${HOME}/.codex:/home/${USER_NAME}/.codex' \
    'mount_5 = ${HOME}/.gemini:/home/${USER_NAME}/.gemini' 'mount_6 = ${HOME}/.agents:/home/${USER_NAME}/.agents' \
    'mount_8 = ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh'
  ours='CLAUDE_CONFIG_DIR=/home/${USER_NAME}/.claude'
  [[ "$2" == environment ]] && echo "env_90 = ${ENV_90-${ours}}"
  [[ -n "${NO_SNAPSHOT:-}" ]] || echo 'mount_7 = ./data/host-claude:/run/host-claude:ro'
  exit 0
fi
printf "[%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"
STUB
}

@test "just setup memory separate keeps logins and memory in the checkout" {
  memory_checkout
  mkdir -p "${repo}/data/memory/claude" "${repo}/data/host-claude"
  touch "${repo}/data/memory/claude/keep" "${repo}/data/host-claude/claude.json" "${repo}/data/host-claude/gitconfig"
  run bash "${repo}/script/local/setup/memory.sh" separate
  assert_success
  assert_output --partial "just docker stop"
  assert [ -e "${repo}/data/memory/claude/keep" ]
  assert [ ! -e "${repo}/data/host-claude/claude.json" ]
  assert [ ! -e "${repo}/data/host-claude/gitconfig" ]
  assert_equal "$(stat -c %a "${repo}/data/memory")" "700"
  run cat "${CALLS}"
  assert_line '[set][--local][volumes.mount_1][/projects:/home/${USER_NAME}/work]'
  assert_line '[set][--local][volumes.mount_2][./data/memory/claude:/home/${USER_NAME}/.claude]'
  assert_line '[set][--local][volumes.mount_3][/data:/data:ro]'
  assert_line '[set][--local][volumes.mount_4][./data/memory/codex:/home/${USER_NAME}/.codex]'
  assert_line '[set][--local][volumes.mount_5][./data/memory/gemini:/home/${USER_NAME}/.gemini]'
  assert_line '[set][--local][volumes.mount_6][./data/memory/agents:/home/${USER_NAME}/.agents]'
  assert_line --partial '[./data/memory/host-claude:/run/host-claude:ro]'
  assert_line --partial '[./data/memory/gh:/home/${USER_NAME}/.config/gh]'
  assert_line '[set][--local][environment.env_90][CLAUDE_CONFIG_DIR=/home/${USER_NAME}/.claude]'
  assert_line --index 9 "[apply]"
}

@test "just setup memory shared goes back to the host's logins and memory" {
  memory_checkout
  sed -i 's#${HOME}/.config/gh:#./data/memory/gh:#; s#${HOME}/\.#./data/memory/#g; s#data/host-claude#data/memory/host-claude#' "${repo}/script/setup.sh"
  mkdir -p "${repo}/data/memory/claude"
  touch "${repo}/data/memory/claude/keep"
  run bash "${repo}/script/local/setup/memory.sh" shared
  assert_success
  assert [ -e "${repo}/data/memory/claude/keep" ]
  run cat "${CALLS}"
  assert_line '[set][--local][volumes.mount_2][${HOME}/.claude:/home/${USER_NAME}/.claude]'
  assert_line '[set][--local][volumes.mount_3][/data:/data:ro]'
  assert_line --partial '[./data/host-claude:/run/host-claude:ro]'
  assert_line --partial '[${HOME}/.config/gh:/home/${USER_NAME}/.config/gh]'
  assert_line '[remove][--local][environment.env_90]'
}

@test "just setup memory login separates only the chosen logins" {
  memory_checkout
  run bash "${repo}/script/local/setup/memory.sh" login claude codex
  assert_success
  assert_equal "$(cat "${repo}/data/login/enabled")" $'claude\ncodex'
  assert_equal "$(stat -c %a "${repo}/data/login")" "700"
  run cat "${CALLS}"
  assert_line '[set][--local][volumes.mount_2][${HOME}/.claude:/home/${USER_NAME}/.claude]'
  assert_line "[apply]"
  run bash "${repo}/script/local/setup/memory.sh" login
  assert_equal "$(cat "${repo}/data/login/enabled")" $'agy\nclaude\ncodex'
  run bash "${repo}/script/local/setup/memory.sh" login codex claude codex
  assert_success
  assert_equal "$(cat "${repo}/data/login/enabled")" $'claude\ncodex'
  touch "${repo}/data/login/keep"
  for mode in shared separate; do
    echo claude >"${repo}/data/login/enabled"
    run bash "${repo}/script/local/setup/memory.sh" "${mode}"
    assert_success
    assert [ ! -e "${repo}/data/login/enabled" ]
  done
  assert [ -e "${repo}/data/login/keep" ]
}

@test "just setup memory refuses a CLI it does not know" {
  memory_checkout
  run bash "${repo}/script/local/setup/memory.sh" login claude gemini
  assert_failure
  assert_output --partial "claude|codex|agy"
  run bash "${repo}/script/local/setup/memory.sh" shared claude
  assert_failure
  assert [ ! -e "${CALLS}" ]
  assert [ ! -e "${repo}/data/login" ]
}

@test "just setup memory leaves the user's own env_90 alone" {
  memory_checkout
  ENV_90=MYVAR=keep run bash "${repo}/script/local/setup/memory.sh" separate
  assert_failure
  assert_output --partial "env_90"
  assert [ ! -e "${CALLS}" ]
  for own in MYVAR=keep CLAUDE_CONFIG_DIR=/opt/mine; do
    ENV_90="${own}" run bash "${repo}/script/local/setup/memory.sh" shared
    assert_success
  done
  run cat "${CALLS}"
  refute_output --partial "env_90"
}

@test "just setup memory changes nothing when it cannot separate everything" {
  memory_checkout
  NO_SNAPSHOT=1 run bash "${repo}/script/local/setup/memory.sh" separate
  assert_failure
  assert_output --partial "/run/host-claude"
  assert_output --partial "setup.local.toml"
  run bash "${repo}/script/local/setup/memory.sh" both
  assert_failure
  assert_output --partial "shared|separate"
  assert [ ! -e "${CALLS}" ]
}

@test "just setup sessions turns messages between sessions on and off" {
  run bash "${repo}/script/local/setup/sessions.sh" on
  assert_success
  assert_output --partial "just docker stop"
  assert [ -e "${repo}/data/sessions" ]
  run bash "${repo}/script/local/setup/sessions.sh" off
  assert_success
  assert [ ! -e "${repo}/data/sessions" ]
  run bash "${repo}/script/local/setup/sessions.sh" maybe
  assert_failure 2
  assert_output --partial "usage: just setup sessions on|off"
}

@test "just setup herdr turns herdr on and off" {
  run bash "${repo}/script/local/setup/herdr.sh" on
  assert_success
  assert_output --partial "just docker stop"
  assert [ -e "${repo}/data/herdr" ]
  run bash "${repo}/script/local/setup/herdr.sh" off
  assert_success
  assert [ ! -e "${repo}/data/herdr" ]
  run bash "${repo}/script/local/setup/herdr.sh" maybe
  assert_failure 2
  assert_output --partial "usage: just setup herdr on|off"
  assert [ ! -e "${repo}/data/herdr" ]
}

@test "just run waits for docker-data and reports startup failure without starting the CLI" {
  cat >"${repo}/script/local/run/host_mounts.sh" <<'STUB'
#!/bin/bash
echo '"/usr/local/bin/docker-data"' >compose.host.yaml
STUB
  cat >"${repo}/script/local/run/compose.sh" <<'STUB'
#!/bin/bash
echo "$*" >>"${CALLS}"
if [[ "$*" == *ai-agent-docker-ready* ]]; then exit 124; fi
if [[ "$1" == logs ]]; then echo "overlay2 cannot mount on overlayfs"; fi
STUB
  run --separate-stderr bash "${repo}/script/local/run/agent.sh" claude </dev/null
  assert_failure
  assert_output ""
  [[ "${stderr}" == *"overlay2 cannot mount on overlayfs"* ]]
  run cat "${CALLS}"
  assert_line --partial ai-agent-docker-ready
  assert_equal "$(tail -1 "${CALLS}")" down
  refute_output --partial claude
}
