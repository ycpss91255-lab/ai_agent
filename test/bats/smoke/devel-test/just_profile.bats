#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  state="${repo}/data/profile/abc"
  export CALLS="${BATS_TEST_TMPDIR}/calls" HOME="${BATS_TEST_TMPDIR}/home" RUNNING=""
  mkdir -p "${repo}/script/hooks/pre" "${BATS_TEST_TMPDIR}/bin" "${HOME}" "${BATS_TEST_TMPDIR}/abc_ws"
  cp -r /lint/local "${repo}/script/local"
  cp /lint/hooks/pre/run.sh "${repo}/script/hooks/pre/run.sh"
  touch -d 2020-01-01 "${repo}/setup.toml"
  printf 'DOCKER_HUB_USER=me\nIMAGE_NAME=ai_agent-1\nPROJECT_NAME=me-ai_agent\n' >"${repo}/.env.generated"
  cat >"${repo}/script/setup.sh" <<'STUB'
#!/bin/bash
if [[ "$1" == show ]]; then
  [[ "$2" == volumes ]] && printf '%s\n' "mount_1 = ${WORKSPACE:-\${WS_PATH\}}:/home/\${USER_NAME}/work" 'mount_2 = ${HOME}/.claude:/home/${USER_NAME}/.claude' \
    'mount_3 = ${HOME}/.codex:/home/${USER_NAME}/.codex' 'mount_4 = ${HOME}/.gemini:/home/${USER_NAME}/.gemini' \
    'mount_5 = ${HOME}/.agents:/home/${USER_NAME}/.agents' 'mount_6 = ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh' \
    'mount_7 = ./data/host-claude:/run/host-claude:ro'
  exit 0
fi
printf "[%s]" "$@" >>"${CALLS}"; echo >>"${CALLS}"
if [[ "$1" == set && "$2" == --base-path ]]; then echo "# ${*:4}" >>"$3/setup.local.toml"; fi
[[ -z "${SETUP_FAILS:-}" ]] || exit 1
if [[ "$1" == apply && "$4" == -o ]]; then
  printf 'DOCKER_HUB_USER=me\nIMAGE_NAME=ai_agent-1\nPROJECT_NAME=me-ai_agent-abc\n' >"$5/.env.generated"
  echo "      - ${PWD}/$5/host-claude:/run/host-claude:ro" >"$5/compose.yaml"
fi
exit 0
STUB
  cat >"${BATS_TEST_TMPDIR}/bin/docker" <<'STUB'
#!/bin/bash
case "$1" in
  ps) [[ "$*" == *"project=me-ai_agent-abc"* ]] && echo "${RUNNING}" ;;
  image) [[ -z "${NO_IMAGE:-}" ]] || { echo "No such image: $3" >&2; exit 1; } ;;
  compose)
    printf "[%s]" "$@" >>"${CALLS}"; echo " project=${PROJECT_NAME}" >>"${CALLS}"
    [[ " $* " != *" exec "* ]] || { echo exec-output; exit "${EXEC_STATUS:-0}"; }
    echo compose-output ;;
esac
exit 0
STUB
  chmod +x "${repo}/script/setup.sh" "${BATS_TEST_TMPDIR}/bin/docker"
  PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
  unset SSH_AUTH_SOCK "${!HERDR_@}"
  compose="[compose][-p][me-ai_agent-abc][-f][data/profile/abc/compose.yaml][-f][data/profile/abc/compose.host.yaml][--env-file][data/profile/abc/.env.generated]"
  bare="${compose/\[-f\]\[data\/profile\/abc\/compose.host.yaml\]/}"
}

profile() { bash "${repo}/script/local/setup/profile.sh" abc "${BATS_TEST_TMPDIR}/abc_ws" "$@"; }
in_profile() { bash "${repo}/script/local/run/in.sh" "$@" </dev/null; }

@test "just setup profile gives a workspace its own settings and shares the image" {
  echo '# mine' >"${repo}/setup.local.toml"
  run profile
  assert_success
  assert_equal "$(cat "${repo}/setup.local.toml")" "# mine"
  assert_equal "$(head -n 1 "${state}/setup.local.toml")" "# mine"
  assert_equal "$(stat -c %a "${state}")" "700"
  run cat "${CALLS}"
  assert_line '[set][--base-path][./data/profile/abc][--local][image.rule_1][string:ai_agent-1]'
  assert_line '[set][--base-path][./data/profile/abc][--local][project.name][me-ai_agent-abc]'
  assert_line "[set][--base-path][./data/profile/abc][--local][volumes.mount_1][${BATS_TEST_TMPDIR}/abc_ws:/home/\${USER_NAME}/work]"
  assert_line '[set][--base-path][./data/profile/abc][--local][volumes.mount_2][${HOME}/.claude:/home/${USER_NAME}/.claude]'
  assert_line '[set][--base-path][./data/profile/abc][--local][volumes.mount_7][./data/profile/abc/host-claude:/run/host-claude:ro]'
  assert_line '[apply][--local-conf][data/profile/abc/setup.local.toml][-o][data/profile/abc]'
  refute_line '[apply]'
}

@test "just setup profile separate keeps the logins inside the profile" {
  run profile separate
  assert_success
  assert_equal "$(stat -c %a "${state}/memory")" "700"
  assert [ ! -e "${repo}/data/memory" ]
  run cat "${CALLS}"
  for name in claude codex gemini agents; do
    assert_line --partial "[./data/profile/abc/memory/${name}:/home/\${USER_NAME}/.${name}]"
  done
  assert_line --partial '[./data/profile/abc/memory/gh:/home/${USER_NAME}/.config/gh]'
  assert_line --partial '[./data/profile/abc/memory/host-claude:/run/host-claude:ro]'
  assert_line '[set][--base-path][./data/profile/abc][--local][environment.env_90][CLAUDE_CONFIG_DIR=/home/${USER_NAME}/.claude]'
}

@test "just setup profile login keeps only the logins inside the profile" {
  run profile login codex
  assert_success
  assert_equal "$(cat "${state}/login/enabled")" "codex"
  assert [ ! -e "${repo}/data/login" ]
  run cat "${CALLS}"
  refute_line --partial 'memory/'
  run profile
  assert_success
  assert_equal "$(cat "${state}/login/enabled")" "codex"
  run --separate-stderr in_profile abc codex
  assert_success
  run jq -r '.services.devel.volumes[] | select(.target == "/home//.codex") | .source' "${state}/compose.host.yaml"
  assert_output "${repo}/data/profile/abc/login/codex"
  run profile shared
  assert [ ! -e "${state}/login/enabled" ]
  assert [ -d "${state}/login/codex" ]
}

@test "just docker run refuses a separate login it cannot mount" {
  run bash "${repo}/script/hooks/pre/run.sh"
  assert_success
  mkdir -p "${repo}/data/login"
  echo codex >"${repo}/data/login/enabled"
  run bash "${repo}/script/hooks/pre/run.sh" --dry
  assert_failure
  assert_output --partial "just run"
}

@test "just setup profile again keeps the user's settings and logins" {
  run profile separate
  echo '# edited' >>"${state}/setup.local.toml"
  rm "${CALLS}"
  run profile
  assert_success
  assert grep -qx '# edited' "${state}/setup.local.toml"
  run cat "${CALLS}"
  refute_line --partial 'memory/claude'
  refute_line --partial 'env_90'
  refute_line --partial 'profile/abc/host-claude'
}

@test "just setup profile refuses bad input and leaves nothing behind" {
  for name in "" ../x -x A "a b" a/b; do
    run bash "${repo}/script/local/setup/profile.sh" "${name}" "${BATS_TEST_TMPDIR}/abc_ws"
    assert_failure
    assert_output --partial "name"
  done
  run bash "${repo}/script/local/setup/profile.sh" abc "${BATS_TEST_TMPDIR}/missing"
  assert_failure
  assert_output --partial "missing"
  run profile both
  assert_failure
  assert_output --partial "shared|separate"
  for options in "login gemini" "shared claude"; do
    # shellcheck disable=SC2086
    run profile ${options}
    assert_failure
    assert_output --partial "claude|codex|agy"
  done
  assert [ ! -e "${repo}/data/profile" ]
  assert [ ! -e "${CALLS}" ]
  SETUP_FAILS=1 run profile
  assert_failure
  assert [ ! -e "${state}/setup.local.toml" ]
}

@test "just in starts the profile's own container and passes arguments and exit code" {
  run profile
  echo '{}' >"${HOME}/.claude.json"
  rm "${CALLS}"
  EXEC_STATUS=7 run --separate-stderr in_profile abc claude -p "a b"
  assert_failure 7
  assert_output "exec-output"
  assert [ -e "${state}/host-claude/claude.json" ]
  assert [ ! -e "${repo}/data/host-claude" ]
  assert_equal "$(cat "${CALLS}")" "${compose}[down] project=me-ai_agent-abc
${compose}[up][-d][devel] project=me-ai_agent-abc
${compose}[exec][-T][-u][root][devel][timeout][5][sh][-c][until [ -e /run/ai_agent-ready ] || [ -e /var/tmp/ai_agent-ready ]; do sleep 0.05; done] project=me-ai_agent-abc
${compose}[exec][-T][devel][claude][-p][a b] project=me-ai_agent-abc"
}

@test "just in never copies the host's settings into a separate profile" {
  run profile separate
  echo '# source = "./data/profile/abc/memory/host-claude"' >>"${state}/setup.local.toml"
  sed -i 's/^# source/source/' "${state}/setup.local.toml"
  echo '{}' >"${HOME}/.claude.json"
  run in_profile abc codex
  assert_success
  assert [ ! -e "${state}/host-claude/claude.json" ]
}

@test "just in enters the running container of the profile" {
  run profile
  rm "${CALLS}"
  PROJECT_NAME=other RUNNING=abc123 NO_IMAGE=1 run in_profile abc shell -c true
  assert_success
  assert_equal "$(cat "${CALLS}")" "${bare}[exec][-T][devel][as-host-user][bash][-c][true] project=me-ai_agent-abc"
}

@test "just in applies edited settings before it starts the container" {
  run profile
  touch -d 2020-01-01 "${state}/setup.local.toml"
  run in_profile abc agy
  assert_equal "$(grep -c '^\[apply\]' "${CALLS}")" "1"
  touch -d 2099-01-01 "${state}/setup.local.toml"
  run in_profile abc agy
  assert_equal "$(grep -c '^\[apply\]' "${CALLS}")" "2"
  SETUP_FAILS=1 run in_profile abc agy
  assert_failure
  assert_equal "$(grep -c '\[up\]' "${CALLS}")" "2"
  touch -d 2020-01-01 "${state}/setup.local.toml"
  touch -d 2099-01-01 "${repo}/setup.toml"
  run in_profile abc agy
  assert_equal "$(grep -c '^\[apply\]' "${CALLS}")" "4"
}

@test "just in refuses to start without the profile's workspace" {
  run profile
  rm "${CALLS}"
  mkdir -p "${HOME}/ws"
  for workspace in "${BATS_TEST_TMPDIR}/gone" '${HOME}/ws' '~/ws'; do
    WORKSPACE="${workspace}" run in_profile abc claude
    assert_failure
    assert_output --partial "${workspace}"
    assert_output --partial "just setup profile abc"
  done
  assert [ ! -e "${CALLS}" ]
}

@test "just in generates the settings again after the checkout moved" {
  run profile
  touch -d 2024-01-01 "${repo}/setup.toml" "${state}/setup.local.toml" "${state}/.env.generated"
  mv "${repo}" "${repo}_moved"
  repo="${repo}_moved"
  rm "${CALLS}"
  run in_profile abc agy
  assert_success
  assert_equal "$(grep -c '^\[apply\]' "${CALLS}")" "1"
}

@test "just setup profile asks to stop a container whose name would change" {
  run profile
  sed -i 's/^PROJECT_NAME=.*/PROJECT_NAME=renamed/' "${repo}/.env.generated"
  rm "${CALLS}"
  RUNNING=abc123 run profile
  assert_failure
  assert_output --partial "just in abc stop"
  assert [ ! -e "${CALLS}" ]
  run profile
  assert_success
}

@test "just run uses the checkout's own compose project" {
  PROJECT_NAME=other run bash "${repo}/script/local/run/compose.sh" exec -T devel true
  assert_equal "$(cat "${CALLS}")" "[compose][-p][me-ai_agent][-f][./compose.yaml][--env-file][./.env.generated][exec][-T][devel][true] project=me-ai_agent"
}

@test "just in does not generate the settings again when nothing is newer" {
  run profile
  touch -d 2024-01-01 "${repo}/setup.toml" "${state}/setup.local.toml" "${state}/.env.generated"
  rm "${CALLS}"
  run in_profile abc agy
  assert_success
  refute grep -q '^\[apply\]' "${CALLS}"
}

@test "just in asks for a build when the image is missing" {
  run profile
  rm "${CALLS}"
  NO_IMAGE=1 run in_profile abc claude
  assert_failure
  assert_output --partial "just docker build"
  assert [ ! -e "${CALLS}" ]
}

@test "just in stop removes only the profile's container" {
  run profile
  rm "${CALLS}"
  run in_profile abc stop
  assert_success
  assert_equal "$(cat "${CALLS}")" "${bare}[down] project=me-ai_agent-abc"
}

@test "just in names the profiles that exist and the commands it knows" {
  run profile
  run in_profile nope claude
  assert_failure
  assert_output --partial "abc"
  assert_output --partial "just setup profile"
  run in_profile ../profile/abc claude
  assert_failure
  run in_profile abc rm
  assert_failure
  assert_output --partial "claude|codex|agy|shell|stop"
}

@test "just in chooses the mounts of the profile, which start as a copy without the home" {
  mkdir -p "${repo}/data" "${BATS_TEST_TMPDIR}/dir"
  printf 'rw\t/a\t/a\n' >"${repo}/data/mounts"
  touch "${repo}/data/home"
  run profile
  assert_success
  assert [ ! -e "${state}/home" ]
  assert_equal "$(cat "${state}/mounts")" $'rw\t/a\t/a'
  run in_profile abc home
  assert_success
  assert [ -e "${state}/home" ]
  run profile
  assert [ -e "${state}/home" ]
  run in_profile abc mount "${BATS_TEST_TMPDIR}/dir" ro
  assert_success
  assert_output --partial "just in abc stop"
  run in_profile abc home off
  assert_success
  run in_profile abc mount /a off
  assert_success
  run profile
  assert_success
  assert_equal "$(cat "${state}/mounts")" $'ro\t'"${BATS_TEST_TMPDIR}/dir"$'\t'"${BATS_TEST_TMPDIR}/dir"
  assert [ ! -e "${state}/home" ]
  assert_equal "$(cat "${repo}/data/mounts")" $'rw\t/a\t/a'
  assert [ -e "${repo}/data/home" ]
}

@test "just in asks for a build when the container does not become ready" {
  profile
  printf '#!/bin/bash\n[[ "$*" != *ai_agent-ready* ]] || exit 124\n' >"${repo}/script/local/run/compose.sh"
  run --separate-stderr in_profile abc claude
  assert_success
  [[ "${stderr}" == *"just docker build"*"just in abc stop"* ]]
}

@test "profiles keep separate Docker data under the same parent" {
  bash "${repo}/script/local/setup/docker-data.sh" "${HOME}"
  profile
  assert [ ! -e "${state}/docker-data" ]
  run in_profile abc docker-data "${HOME}"
  assert_success
  assert_output --partial "just in abc stop"
  assert [ -d "${HOME}/ai-agent-profile-abc" ]
  assert [ -d "${HOME}/ai-agent-default" ]
}
