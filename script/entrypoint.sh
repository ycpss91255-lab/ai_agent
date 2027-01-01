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
    sh -c "first=$((RANDOM % 4096 + 256)); while [ \"\${first}\" -gt 0 ]; do : & wait; first=\$((first - 1)); done"
  fi
}

# ── XDG_RUNTIME_DIR: Docker makes it as root when only a directory in it is mounted ──
_own_runtime_dir() {
  local dir="${XDG_RUNTIME_DIR:-}" host_uid owner
  [[ -d "${dir}" && "$(stat -c '%u %a' "${dir}")" == "0 755" && "$(findmnt -n -o TARGET -T "${dir}")" == / ]] || return 0
  read -r _ host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}"
  owner="$(id -u):$(id -g)"
  if [[ "${host_uid}" != 0 ]]; then owner=0:0; fi
  sudo chown "${owner}" "${dir}" && sudo chmod 0700 "${dir}" || echo "WARNING: ${dir} is not writable." >&2
}

# ── DinD: start the internal Docker daemon ──
_start_dockerd() {
  local host_uid args=()
  read -r _ host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}"
  if [[ "${host_uid}" != 0 ]]; then
    args=(--add-runtime=rootless=/usr/local/bin/runc-rootless --default-runtime=rootless)
  fi
  pgrep -x dockerd >/dev/null || sudo rm -f /var/run/docker.pid /var/run/docker/containerd/containerd.pid
  if [[ -n "${1:-}" ]]; then
    sudo /usr/local/bin/docker-data daemon "$1" "${args[@]}" </dev/null &
    local pid=$! info
    for _ in {1..60}; do
      if ! ps -p "${pid}" >/dev/null; then
        wait "${pid}" || true
        return 1
      fi
      if info="$(docker info --format '{{.Driver}} {{.DockerRootDir}}' 2>/dev/null)"; then
        [[ "${info}" == "overlay2 /var/lib/docker" ]] && return 0
        echo "docker-data: expected overlay2 /var/lib/docker, got ${info}" >&2
        return 1
      fi
      sleep 0.5
    done
    echo "docker-data: overlay2 daemon did not become ready" >&2
    return 1
  fi
  sudo sh -c "nohup dockerd ${args[*]} >/var/log/dockerd.log 2>&1 &"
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

_own_runtime_dir
_spread_pids
touch "${READY_FILE:-/run/ai_agent-ready}" 2>/dev/null || sudo touch /run/ai_agent-ready >/dev/null 2>&1 || touch /var/tmp/ai_agent-ready
if [[ "${1:-}" == /usr/local/bin/docker-data ]]; then
  [[ -z "${DOCKER_HOST:-}" ]] || exit 1
  _start_dockerd "$2" || exit 1
  sudo touch /run/ai-agent-docker-ready
  shift 2
  if (( ! $# )); then set -- bash; fi
else
  if [[ -z "${DOCKER_HOST:-}" ]]; then _start_dockerd; fi
fi
_load_encrypted_env
set -- as-host-user "$@"
