if [[ -z "${AS_HOST_USER:-}" ]] && read -r _ _host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}" && [[ "${_host_uid}" != 0 ]]; then
  exec as-host-user bash
fi
unset _host_uid
