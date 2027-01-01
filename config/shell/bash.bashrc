if [[ "${EUID}" != 0 && -z "${AS_HOST_USER:-}" ]] && read -r _ _host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}" && [[ "${_host_uid}" != 0 ]]; then
  mapfile -d '' -t _argv <"/proc/$$/cmdline"
  if [[ "${_argv[0]}" == -* ]]; then _argv=(bash -l "${_argv[@]:1}"); fi
  exec as-host-user bash "${_argv[@]:1}"
fi
unset _host_uid
claude() { /opt/agent-cli/bin/claude "$@"; }
codex() { /opt/agent-cli/bin/codex "$@"; }
agy() { /opt/agent-cli/bin/agy "$@"; }
