#!/usr/bin/env bash
#
# ai_agent container bringup. SOURCED by base's orchestrator
# (/usr/local/lib/base/entrypoint.sh), so: no exec, no base plumbing.

# ── Claude Code names its session list entries after pids: start them apart ──
_spread_pids() {
  local proc="${PROC_DIR:-/proc}" max first
  [[ "${proc}/1/ns/mnt" -ef "${proc}/self/ns/mnt" ]] || return 0
  max="$(<"${proc}/sys/kernel/pid_max")"
  first="$(shuf -i "1000-$((max / 8 * 7))" -n 1)"
  if ! sudo sh -c "echo ${first} >${proc}/sys/kernel/ns_last_pid" 2>/dev/null; then
    for ((first = RANDOM % 4096 + 256; first > 0; first--)); do : & wait; done
  fi
}

# ── DinD: start the internal Docker daemon ──
_start_dockerd() {
  local host_uid args=""
  read -r _ host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}"
  if [[ "${host_uid}" != 0 ]]; then
    args="--add-runtime=rootless=/usr/local/bin/runc-rootless --default-runtime=rootless"
  fi
  pgrep -x dockerd >/dev/null || sudo rm -f /var/run/docker.pid /var/run/docker/containerd/containerd.pid
  sudo sh -c "nohup dockerd ${args} >/var/log/dockerd.log 2>&1 &"
  echo "Waiting for Docker daemon..."
  if timeout 30 sh -c 'until docker info >/dev/null 2>&1; do sleep 1; done'; then
    echo "Docker daemon is ready."
  else
    echo "WARNING: dockerd did not start; see /var/log/dockerd.log. Continuing without DinD." >&2
  fi
}

# ── API keys: decrypt .env.gpg if present ──
_load_encrypted_env() {
  local enc="${WS_PATH:-${HOME}/work}/.env.gpg" decrypted key value
  [[ -f "${enc}" ]] || return 0
  echo "Encrypted API keys detected. Enter passphrase to decrypt:"
  decrypted="$(gpg --quiet --decrypt --batch --passphrase-fd 0 "${enc}" </dev/tty)"
  while IFS='=' read -r key value; do
    [[ -z "${key}" || "${key}" == \#* ]] && continue
    export "${key}=${value}"
  done <<<"${decrypted}"
  echo "API keys loaded."
}

_spread_pids
if [[ -z "${DOCKER_HOST:-}" ]]; then _start_dockerd; fi
_load_encrypted_env
set -- as-host-user "$@"
