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

@test "upgrade preserves custom sources and extra mounts and restores other missing defaults" {
  fixture shared
  sed -i 's|"${HOME}/.codex"|"/custom"|;s|/run/host-claude|/extra|' setup.local.toml
  run bash script/local/setup/memory.sh login
  assert_success
  assert_line 'volumes.mount_4 /custom:/home/${USER_NAME}/.codex'
  assert_line 'volumes.mount_7 ./data/host-claude:/extra:ro'
  assert_line 'volumes.mount_9 ./data/host-claude:/run/host-claude:ro'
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

@test "startup uses private storage for new home mounts and keeps their access mode" {
  fixture separate
  cat >>setup.toml <<'MOUNT'

[[volumes]]
source = "${HOME}/.example"
target = "/home/${USER_NAME}/.example"
mode = "ro"
MOUNT
  run bash script/local/setup/upgrade.sh
  assert_success
  assert_line 'volumes.mount_9 ./data/memory/example:/home/${USER_NAME}/.example:ro'
  assert [ -d data/memory/example ]
}
