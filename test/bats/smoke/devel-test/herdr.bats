#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  unset "${!HERDR_@}"
  export HOME="${BATS_TEST_TMPDIR}/home" PATH="${BATS_TEST_TMPDIR}:$PATH"
  mkdir -p "$HOME/.gemini/config"
  export AS_HOST_USER=1
  export HERDR_ENV=1 HERDR_PANE_ID=w1:p2 HERDR_SOCKET_PATH="$HOME/socket"
  export HERDR_BIN_PATH="$BATS_TEST_TMPDIR/herdr" AI_AGENT_HERDR_SHELL=1
  cat >"$BATS_TEST_TMPDIR/bwrap" <<'SCRIPT'
#!/bin/bash
while [[ "$1" != -- ]]; do
  if [[ "$1" == --ro-bind && "$3" == /etc/codex ]]; then cp "$2/hooks.json" "$HOME/merged"; fi
  if [[ "$1" == --ro-bind && "$3" == "$HOME/.gemini/config/hooks.json" ]]; then cp "$2" "$HOME/merged"; fi
  shift
done
shift
exec "$@"
SCRIPT
  chmod +x "$BATS_TEST_TMPDIR/bwrap"
  cat >"$HERDR_BIN_PATH" <<'SCRIPT'
#!/bin/bash
echo "$*" >>"$HOME/log"
echo ignored
exit 1
SCRIPT
  cat >"$BATS_TEST_TMPDIR/claude" <<'SCRIPT'
#!/bin/bash
set -eu
[[ -z "${HERDR_ENV:-}" && "$HERDR_SOCKET_PATH" == "$HOME/socket" ]]
case ${0##*/} in
  claude) [[ "$1" == --settings ]]; file="$2"; shift 2 ;;
  codex) file="$HOME/merged" ;;
  agy) [[ "$1" == --no-server ]]; shift; file="$HOME/merged" ;;
esac
[[ "$1" == 'two words' ]]
for event in "$@"; do
  [[ "$event" != 'two words' ]] || continue
  cmd=$(jq -er --arg event "$event" '(.hooks[$event][0].hooks[0] // .["ai-agent-herdr"][$event][0]).command' "$file")
  result=$(bash -c "$cmd" <<<"{\"hook_event_name\":\"$event\",\"hookEventName\":\"$event\"}")
  [[ -z "$result" || "$result" == '{}' ]]
done
exit 37
SCRIPT
  chmod +x "$HERDR_BIN_PATH" "$BATS_TEST_TMPDIR/claude"
  ln -s claude "$BATS_TEST_TMPDIR/codex"
  ln -s claude "$BATS_TEST_TMPDIR/agy"
}

@test "Claude and Codex report shell turns and release even on failure" {
  for cli in claude codex; do
    : >"$HOME/log"
    run herdr-run "$BATS_TEST_TMPDIR/$cli" 'two words' UserPromptSubmit PermissionRequest PostToolUse Stop
    assert_failure 37
    assert_output ""
    args="w1:p2 --source ai-agent:$cli --agent container-$cli"
    assert_equal "$(cat "$HOME/log")" "pane report-agent $args --state idle
pane report-agent $args --state working
pane report-agent $args --state blocked
pane report-agent $args --state working
pane report-agent $args --state idle
pane release-agent $args"
  done
}

@test "agy merges private hooks without claiming approval detection" {
  file="$HOME/.gemini/config/hooks.json"
  echo '{"existing":{"Stop":[]}}' >"$file"
  run herdr-run "$BATS_TEST_TMPDIR/agy" 'two words' PreInvocation Stop
  assert_failure 37
  assert_equal "$(cat "$file")" '{"existing":{"Stop":[]}}'
  assert jq -e '.existing and (."ai-agent-herdr" | has("PermissionRequest") | not)' "$HOME/merged"
  args="w1:p2 --source ai-agent:agy --agent container-agy"
  assert_equal "$(cat "$HOME/log")" "pane report-agent $args --state idle
pane report-agent $args --state working
pane report-agent $args --state idle
pane release-agent $args"
}

@test "direct launches and shells without herdr do not self-report" {
  refute test -e /etc/codex/hooks.json
  for cli in claude codex agy; do
    AI_AGENT_HERDR_SHELL="" run /opt/agent-cli/bin/"$cli" --version
    assert_success
    HERDR_ENV="" run /opt/agent-cli/bin/"$cli" --version
    assert_success
  done
  refute test -e "$HOME/log"
}
