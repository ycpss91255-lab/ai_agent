#!/usr/bin/env bats

setup() {
  load "${BATS_TEST_DIRNAME}/test_helper"
  cd "${BATS_TEST_TMPDIR}"
  mkdir script
  cp -r /lint/local script/
  cp /lint/setup.toml .
  cat >script/setup.sh <<'STUB'
#!/usr/bin/env python3
import sys, tomllib
from pathlib import Path

args = sys.argv[1:]
root = Path(args[args.index("--base-path")+1]) if "--base-path" in args else Path(".")
if args[:2] == ["show", "volumes"]:
    for file in ("setup.local.toml", "setup.toml"):
        if (root/file).exists():
            for i, v in enumerate(tomllib.loads((root/file).read_text())["volumes"], 1):
                print(f'mount_{i} = {v["source"]}:{v["target"]}' + (":"+v["mode"] if "mode" in v else ""))
            break
elif args[0] == "set":
    print(*args[-2:], file=sys.stderr)
STUB
  chmod +x script/setup.sh
}

fixture() { cp "${BATS_TEST_DIRNAME}/rc4/$1.toml" setup.local.toml; }

@test "rc4 shared gains the host gh mount" {
  fixture shared
  run bash script/local/setup/memory.sh shared
  assert_success
  assert_line 'volumes.mount_8 ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh'
  assert_output --partial 'omit-mount'
}

@test "rc4 separate gains private gh storage without importing a host login" {
  fixture separate
  run bash script/local/setup/memory.sh separate
  assert_success
  assert_line 'volumes.mount_8 ./data/memory/gh:/home/${USER_NAME}/.config/gh'
  assert [ -d data/memory/gh ]
}

@test "upgrade preserves custom sources and extra mounts without restoring removed defaults" {
  fixture shared
  sed -i 's|"${HOME}/.codex"|"/custom"|;s|/run/host-claude|/extra|' setup.local.toml
  run bash script/local/setup/upgrade.sh list
  assert_success
  assert_line '/custom:/home/${USER_NAME}/.codex'
  assert_line './data/host-claude:/extra:ro'
  refute_output --partial '/run/host-claude'
}

@test "an explicit omission keeps a default mount out" {
  fixture shared
  echo '# omit-mount /home/${USER_NAME}/.config/gh' >>setup.local.toml
  run bash script/local/setup/memory.sh shared
  assert_success
  refute_output --partial '.config/gh'
}

@test "a custom mount under memory does not change shared mode during startup" {
  fixture shared
  cat >>setup.local.toml <<'MOUNT'

[[volumes]]
source = "./data/memory/custom"
target = "/custom"
MOUNT
  run bash script/local/setup/upgrade.sh
  assert_success
  assert_line 'volumes.mount_9 ${HOME}/.config/gh:/home/${USER_NAME}/.config/gh'
}

@test "unlisted targets stay absent during upgrades" {
  fixture separate
  cat >>setup.toml <<'MOUNT'

[[volumes]]
source = "${HOME}/.example"
target = "/home/${USER_NAME}/.example"
mode = "ro"
MOUNT
  run bash script/local/setup/upgrade.sh
  assert_success
  refute_output --partial '.example'
  assert [ ! -d data/memory/example ]
}

@test "rc4 omissions of Claude and Codex survive startup and workspace setup" {
  fixture shared
  sed -i '16,23d' setup.local.toml
  for action in list apply; do
    run bash script/local/setup/upgrade.sh "$action"
    assert_success
    refute_output --partial '/.codex'
    refute_output --partial '/.claude'
    assert_output --partial '/.config/gh'
  done
}

@test "equivalent gh targets in settings and extra mounts prevent duplicates" {
  echo USER_NAME=me >.env.generated
  export HOME=/home/me
  for target in '/home/me/.config/gh' '/home/${USER_NAME}/.config/gh/' '${HOME}/.config/gh/'; do
    fixture shared
    printf '\n[[volumes]]\nsource = "/custom"\ntarget = "%s"\n' "$target" >>setup.local.toml
    run bash script/local/setup/upgrade.sh
    assert_success
    assert_output ""
  done
  fixture shared
  mkdir data
  printf 'ro\t/custom\t/home/me/.config/gh/\n' >data/mounts
  run bash script/local/setup/upgrade.sh
  assert_success
  assert_output ""
}

@test "custom memory never imports host gh on upgrade" {
  fixture shared
  sed -i 's|"${HOME}/.codex"|"/private"|' setup.local.toml
  run bash script/local/setup/upgrade.sh
  assert_success
  refute_output --partial 'volumes.mount_'
  assert_output --partial 'just setup mount'
  assert_equal "${#lines[@]}" 1
}

@test "absolute host sources and targets switch to private memory" {
  fixture shared
  export HOME=/home/me
  echo USER_NAME=me >.env.generated
  sed -i 's|${HOME}/.codex|/home/me/.codex|;s|/home/${USER_NAME}/.codex|/home/me/.codex/|' setup.local.toml
  run bash script/local/setup/memory.sh separate
  assert_success
  assert_line 'volumes.mount_4 ./data/memory/codex:/home/me/.codex/'
}

@test "separate warns for each custom source and keeps it" {
  fixture shared
  echo USER_NAME=me >.env.generated
  sed -i 's|${HOME}/.codex|/custom/code|;s|${HOME}/.claude|/custom/chat|' setup.local.toml
  run bash script/local/setup/memory.sh separate
  assert_success
  assert_line 'setup memory: warning: /home/me/.claude is not separated (custom source: /custom/chat)'
  assert_line 'setup memory: warning: /home/me/.codex is not separated (custom source: /custom/code)'
  assert_line 'volumes.mount_4 /custom/code:/home/${USER_NAME}/.codex'
  assert_line 'volumes.mount_5 ./data/memory/gemini:/home/${USER_NAME}/.gemini'
  for mode in shared login; do
    run bash script/local/setup/memory.sh "$mode"
    assert_success
    refute_output --partial 'is not separated'
  done
}

@test "separate warns only for extra mounts over profile memory" {
  export AI_AGENT_PROFILE=work
  mkdir -p data/profile/work
  cp "${BATS_TEST_DIRNAME}/rc4/shared.toml" data/profile/work/setup.local.toml
  echo USER_NAME=me >data/profile/work/.env.generated
  printf 'rw\t/other\t/home/me/.agents\n' >data/mounts
  printf 'ro\t/custom\t/home/me/.config/gh\nrw\t/chat\t/home/me/.claude/projects\nrw\t/docs\t/home/me/.codex-docs\n' >data/profile/work/mounts
  run bash script/local/setup/memory.sh separate
  assert_success
  assert_line 'setup memory: warning: /home/me/.config/gh is not separated (extra mount: /custom)'
  assert_line 'setup memory: warning: /home/me/.claude/projects is not separated (extra mount: /chat)'
  refute_output --partial 'extra mount: /docs'
  refute_output --partial 'extra mount: /other'
}
