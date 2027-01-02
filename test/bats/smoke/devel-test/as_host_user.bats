#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  unset AS_HOST_USER
  stubs="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "${stubs}"
  export AS_HOST_USER_UID_MAP="${BATS_TEST_TMPDIR}/uid_map"
}

stub() {
  printf '#!/bin/sh\n%s\n' "$2" >"${stubs}/$1"
  chmod +x "${stubs}/$1"
  PATH="${stubs}:${PATH}"
}

rootful()  { echo "0 0 4294967295" >"${AS_HOST_USER_UID_MAP}"; }
rootless() { echo "0 1000 1" >"${AS_HOST_USER_UID_MAP}"; }

@test "as-host-user runs the command unchanged under rootful Docker" {
  rootful
  stub sudo 'echo "sudo was called"; exit 99'
  run as-host-user id -u
  assert_success
  assert_output "$(id -u)"
}

@test "as-host-user maps the user onto the host user under rootless Docker" {
  rootless
  stub sudo 'echo "sudo $*"'
  run as-host-user touch probe
  assert_success
  assert_output --partial "unshare --user --map-user=$(id -u) --map-group=$(id -g) --"
  assert_output --regexp 'touch probe$'
}

@test "as-host-user hands the home directory to the mapped user" {
  rootless
  stub sudo 'echo "sudo $*"'
  run as-host-user true
  assert_success
  assert_line --partial "sudo find ${HOME} -xdev -user $(id -u) -exec chown -h 0:0"
}

@test "as-host-user does not enter the namespace twice" {
  rootless
  stub sudo 'echo "sudo was called"; exit 99'
  AS_HOST_USER=1 run as-host-user echo inside
  assert_success
  assert_output "inside"
}

@test "as-host-user replaces a terminal type the container does not know" {
  rootful
  for pair in xterm-ghostty:xterm-256color ../x:xterm-256color tmux-256color:tmux-256color xterm:xterm dumb:dumb; do
    TERM="${pair%%:*}" run as-host-user printenv TERM
    assert_output "${pair#*:}"
  done
  run env -u TERM as-host-user sh -c 'echo "${TERM-unset}"'
  assert_output "unset"
}

@test "agent CLIs start through as-host-user" {
  stub as-host-user 'echo "as-host-user $*"'
  for cli in claude codex agy; do
    run "${cli}" --version
    assert_success
    assert_output "as-host-user /usr/local/bin/${cli} --version"
  done
}

@test "an interactive shell moves to the host user under rootless Docker" {
  rootless
  stub as-host-user 'echo "as-host-user $*"'
  run bash -i </dev/null
  assert_output --partial "as-host-user bash"
}

@test "an interactive shell keeps its command, arguments and status under rootless Docker" {
  rootless
  stub as-host-user 'echo mapped; AS_HOST_USER=1 exec "$@"'
  run bash -ic 'echo "ran $0 [$1] $#"; exit 5' name "a b"
  assert_failure 5
  assert_line "mapped"
  assert_line "ran name [a b] 1"
}

@test "a root shell stays root under rootless Docker" {
  rootless
  stub as-host-user 'echo "as-host-user $*"'
  run sudo env HOME="${HOME}" PATH="${PATH}" AS_HOST_USER_UID_MAP="${AS_HOST_USER_UID_MAP}" bash -ic 'echo "uid $(id -u)"'
  assert_line "uid 0"
}

@test "as-host-user runs the command unchanged for root" {
  rootless
  run sudo env HOME="${HOME}" AS_HOST_USER_UID_MAP="${AS_HOST_USER_UID_MAP}" /usr/local/bin/as-host-user id -u
  assert_success
  assert_output "0"
}

@test "an interactive shell keeps its script and arguments under rootless Docker" {
  rootless
  stub as-host-user 'echo mapped; AS_HOST_USER=1 exec "$@"'
  echo 'echo "script [$1]"; exit 6' >"${BATS_TEST_TMPDIR}/s.sh"
  run bash -i "${BATS_TEST_TMPDIR}/s.sh" "q w"
  assert_failure 6
  assert_line "mapped"
  assert_line "script [q w]"
}

@test "a login shell finds the agent CLI wrappers" {
  run bash -lc 'command -v claude'
  assert_success
  assert_output "/opt/agent-cli/bin/claude"
}

@test "an interactive shell stays as it is under rootful Docker" {
  rootful
  stub as-host-user 'echo "as-host-user $*"'
  run bash -ic 'echo unmapped'
  assert_output --partial "unmapped"
  refute_output --partial "as-host-user bash"
}

@test "the entrypoint runs its command through as-host-user" {
  stub sudo 'exit 0'
  stub docker 'exit 0'
  run bash -c '. /entrypoint.sh; echo "argv: $*"' bash claude --resume
  assert_success
  assert_line "argv: as-host-user claude --resume"
}

@test "an interactive shell with the host's startup files still moves and starts the image's CLIs" {
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}/.local/bin"
  echo 'PATH="${HOME}/.local/bin:${PATH}"' >"${HOME}/.bashrc"
  printf '#!/bin/sh\necho "the host'"'"'s"\n' | tee "${HOME}/.local/bin/claude" "${HOME}/.local/bin/codex" >"${HOME}/.local/bin/agy"
  chmod +x "${HOME}"/.local/bin/*
  rootful
  for cli in claude codex agy; do
    run bash -ic "${cli} --version"
    assert_success
    refute_output --partial "the host's"
  done
  rootless
  stub as-host-user 'echo "as-host-user $*"'
  run bash -i </dev/null
  assert_output --partial "as-host-user bash"
}

@test "as-host-user leaves the owner of mounted directories alone" {
  rootless
  export HOME="${BATS_TEST_TMPDIR}/home" CALLS="${BATS_TEST_TMPDIR}/calls"
  mkdir -p "${HOME}/own" "${HOME}/.cache/mix" "${HOME}/a [b]" "${HOME}/a b"
  touch "${HOME}/file"
  export AS_HOST_USER_MOUNTINFO="${BATS_TEST_TMPDIR}/mountinfo"
  printf '1 2 0:1 / %s rw - ext4 /dev/x rw\n' / "${HOME}/.cache/mix" "${HOME}/a\\040[b]" "${HOME}/file" >"${AS_HOST_USER_MOUNTINFO}"
  stub sudo '[ "$1" != find ] || exec "$@"'
  stub chown 'shift 2; printf "%s\n" "$@" >>"${CALLS}"'
  run as-host-user true
  assert_success
  assert_equal "$(LC_ALL=C sort "${CALLS}")" "${HOME}
${HOME}/.cache
${HOME}/a b
${HOME}/own"
}

@test "rootless ownership and seeding exclude other starts but the CLI holds no lock" {
  rootless
  export HOME="${BATS_TEST_TMPDIR}/home" HOST_GITCONFIG="${BATS_TEST_TMPDIR}/gitconfig"
  mkdir "${HOME}"
  echo '[user] name = fixture' >"${HOST_GITCONFIG}"
  stub sudo '
    if [ "$1" = find ]; then
      if flock -n /run true; then
        tmp=$(mktemp "${HOME}/.gitconfig.XXXXXXXX")
        rm "$tmp"
        exec find "$tmp"
      fi
      touch "${HOME}/found"
      exit 0
    fi
    while [ "$1" != -- ]; do shift; done
    shift
    exec "$@"'
  stub install '
    if flock -n /run true; then exit 42; fi
    touch "${HOME}/seeded"
    exec /usr/bin/install "$@"'
  run as-host-user sh -c '
    flock -n /run true || exit 1
    for fd in /proc/self/fd/*; do
      [ ! "$fd" -ef /run ] || exit 2
    done
    git config --global user.name'
  assert_success
  assert_output fixture
  assert [ -f "${HOME}/found" ]
  assert [ -f "${HOME}/seeded" ]
}

host_shell_files() {
  rootful
  export HOME="${BATS_TEST_TMPDIR}/home" HISTFILE=/dev/null
  mkdir -p "${HOME}/.local/bin"
  for cli in claude codex agy host-tool; do
    ln -s /bin/false "${HOME}/.local/bin/${cli}"
  done
  for file in .bashrc .profile; do
    cat >"${HOME}/${file}" <<'RC'
export PATH="$HOME/.local/bin:$PATH"
export DOCKER_HOST=unix:///run/user/1000/docker.sock
export STARTED_FROM="${BASH_SOURCE[0]}"
RC
  done
}

@test "Bash keeps the image wrappers and inner Docker after host startup files" {
  host_shell_files
  unset DOCKER_HOST
  for flags in -ic -lc -ilc; do
    file=.profile
    if [[ "${flags}" == -ic ]]; then file=.bashrc; fi
    run bash "${flags}" '
      echo "$STARTED_FROM"
      type -P host-tool
      echo "docker=${DOCKER_HOST-unset}"
      type -P claude codex agy
      bash -c "command -v claude codex agy; test -z \"\$DOCKER_HOST\""
    '
    assert_success
    assert_line "${HOME}/${file}"
    assert_line "${HOME}/.local/bin/host-tool"
    assert_line "docker=unset"
    for cli in claude codex agy; do
      assert_line "/opt/agent-cli/bin/${cli}"
      refute_line "${HOME}/.local/bin/${cli}"
    done
  done
}

@test "Bash preserves the selected host Docker socket and image CLIs" {
  host_shell_files
  export DOCKER_HOST=unix:///run/selected.sock
  for flags in -ic -lc; do
    run bash "${flags}" 'printenv DOCKER_HOST; type -P claude codex agy'
    assert_success
    assert_line "${DOCKER_HOST}"
    for cli in claude codex agy; do assert_line "/opt/agent-cli/bin/${cli}"; done
  done
}
