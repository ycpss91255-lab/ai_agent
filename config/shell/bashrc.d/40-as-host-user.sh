if [[ "${EUID}" != 0 && -z "${AS_HOST_USER:-}" ]] && read -r _ _host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}" && [[ "${_host_uid}" != 0 ]]; then
  _bash=(bash)
  if shopt -q login_shell; then _bash+=(-l); fi
  if [[ -n "${BASH_EXECUTION_STRING+x}" ]]; then
    exec as-host-user "${_bash[@]}" -ic "${BASH_EXECUTION_STRING}" "$0" "$@"
  fi
  exec as-host-user "${_bash[@]}"
fi
unset _host_uid
