if [[ -z "${HOME:-}" || -v _agent_home || -o posix ]]; then return; fi
if ! shopt -q login_shell; then
  mapfile -d '' -t _agent_args <"/proc/$$/cmdline"
  case " ${_agent_args[*]} " in
    *" --rcfile "* | *" --init-file "*) unset _agent_args; return ;;
  esac
  unset _agent_args
fi
_agent_home="${HOME}"
HOME=/etc/agent-cli
