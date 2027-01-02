HOME="${_agent_home}"
_agent_docker_host="${DOCKER_HOST-}"
_agent_docker_set="${DOCKER_HOST+x}"
if shopt -q login_shell; then
  for _agent_file in .bash_profile .bash_login .profile; do
    if [[ -r "${HOME}/${_agent_file}" ]]; then
      . "${HOME}/${_agent_file}"
      break
    fi
  done
  unset _agent_file
elif [[ -r "${HOME}/.bashrc" ]]; then
  . "${HOME}/.bashrc"
fi
if [[ -n "${_agent_docker_set}" ]]; then
  export DOCKER_HOST="${_agent_docker_host}"
else
  unset DOCKER_HOST
fi
unset _agent_docker_set _agent_docker_host
for _agent_cli in claude codex agy; do
  unalias "${_agent_cli}" 2>/dev/null || true
  unset -f "${_agent_cli}"
done
unset _agent_cli
_agent_bin=/opt/agent-cli/bin
_agent_path=":${PATH}:"
_agent_path="${_agent_path//:${_agent_bin}:/:}"
export PATH="${_agent_bin}${_agent_path%:}"
unset _agent_bin _agent_path
