#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  repo="${BATS_TEST_TMPDIR}/repo"
  export HOME="${BATS_TEST_TMPDIR}/host"
  mkdir -p "${repo}/script" "${HOME}/.config/gh"
  cp -r /lint/local "${repo}/script/local"
}

hosts() { cat >"${HOME}/.config/gh/hosts.yml"; }

hint() { bash "${repo}/script/local/run/gh_login.sh"; }

@test "a gh login in the keyring gives a hint on stderr only" {
  printf 'github.com:\n    git_protocol: https\n    users:\n        me:\n    user: me\n' | hosts
  run --separate-stderr hint
  assert_success
  assert_output ""
  assert_equal "${#stderr_lines[@]}" 1
  [[ "${stderr}" == *github.com*"gh auth login --insecure-storage"* ]]
}

@test "a gh login in the file gives no hint" {
  printf 'github.com:\n    users:\n        me:\n            oauth_token: fake\n    git_protocol: https\n    oauth_token: fake\n    user: me\n' | hosts
  run hint
  assert_success
  assert_output ""
  printf 'github.com:\n    oauth_token: fake\n    user: me\n' | hosts
  run hint
  assert_success
  assert_output ""
}

@test "only the active gh account counts" {
  printf 'github.com:\n    users:\n        "1":\n        me:\n            oauth_token: fake\n    user: "1"\n' | hosts
  run hint
  assert_success
  assert_output --partial "github.com"
  refute_output --partial "fake"
  sed -i 's/user: "1"/user: me/' "${HOME}/.config/gh/hosts.yml"
  run hint
  assert_success
  assert_output ""
}

@test "an expiring gh login in the file gives no hint" {
  printf 'github.com:\n    users:\n        me:\n            refreshable_oauth_token:\n                access_token: fake\n                refresh_token: fake\n    user: me\n' | hosts
  run hint
  assert_success
  assert_output ""
}

@test "the gh hint names only the hosts whose login is in the keyring" {
  printf 'ghe.test:\n    users:\n        me:\n    user: me\ngithub.com:\n    oauth_token: fake\n    user: me\n' | hosts
  run hint
  assert_success
  assert_output --partial "ghe.test"
  refute_output --partial "github.com"
}

@test "there is no gh hint without gh, without a login or with separate memory" {
  run hint
  assert_success
  assert_output ""
  : | hosts
  run hint
  assert_success
  assert_output ""
  printf 'github.com:\n    users:\n        me:\n    user: me\n' | hosts
  mkdir -p "${BATS_TEST_TMPDIR}/bin"
  for tool in bash awk dirname grep; do ln -s "$(command -v "${tool}")" "${BATS_TEST_TMPDIR}/bin/${tool}"; done
  PATH="${BATS_TEST_TMPDIR}/bin" run hint
  assert_success
  assert_output ""
  mkdir -p "${repo}/data/profile/abc"
  printf '[[volumes]]\nsource = "./data/profile/abc/memory/gh"\n' >"${repo}/data/profile/abc/setup.local.toml"
  AI_AGENT_PROFILE=abc run hint
  assert_success
  assert_output ""
  run hint
  assert_output --partial "github.com"
  printf '[[volumes]]\nsource = "./data/memory/gh"\n' >"${repo}/setup.local.toml"
  run hint
  assert_success
  assert_output ""
}
