#!/usr/bin/env bash
set -euo pipefail

home_mounted=""
if mountpoint -q "${HOME}"; then home_mounted=1; fi
if [[ -n "${WS_PATH:-}" && -d "${WS_PATH}" && ( -z "${home_mounted}" || "${HOME}/work" -ef "${WS_PATH}" ) && "${PWD}/" == "${HOME}/work/"* && -x "${WS_PATH}${PWD#"${HOME}/work"}" ]]; then
  cd "${WS_PATH}${PWD#"${HOME}/work"}"
fi

if [[ -n "${TERM:-}" && ( "${TERM}" == */* || ! ( -e "/lib/terminfo/${TERM:0:1}/${TERM}" || -e "/usr/share/terminfo/${TERM:0:1}/${TERM}" ) ) ]]; then
  export TERM=xterm-256color
fi
read -r _ host_uid _ <"${AS_HOST_USER_UID_MAP:-/proc/self/uid_map}"
seed='copy() (
    [ ! -e "$2" ] && [ -s "$1" ] || exit 0
    tmp="$(mktemp "$2.XXXXXXXX")" || exit 1
    trap "rm -f -- \"\$tmp\"" EXIT
    install -m 0600 "$1" "$tmp" || exit 1
    if [ "$2" = "${HOME}/.gitconfig" ]; then
      sed -i "s#!.*gh auth git-credential#!/usr/bin/gh auth git-credential#" "$tmp" || exit 1
    fi
    ln -T -- "$tmp" "$2" 2>/dev/null || [ -e "$2" ]
  )
  if ! mountpoint -q "${HOME}"; then
    copy "${HOST_CLAUDE_JSON:-/run/host-claude/claude.json}" "${HOME}/.claude.json" || exit 1
    copy "${HOST_GITCONFIG:-/run/host-claude/gitconfig}" "${HOME}/.gitconfig" || exit 1
  fi
  seed-claude-json
  exec "$@"'
if [[ "${EUID}" == 0 || -n "${AS_HOST_USER:-}" ]]; then
  exec "$@"
fi
if [[ "${host_uid}" == 0 ]]; then
  exec sh -c "${seed}" sh "$@"
fi
mapped=(sudo -E unshare --user --map-user="$(id -u)" --map-group="$(id -g)" --
  env AS_HOST_USER=1 HOME="${HOME}" USER="$(id -un)" LOGNAME="$(id -un)" PATH="${PATH}")
if [[ -z "${home_mounted}" ]]; then
  exec {lock}</run
  flock "${lock}"
  if [[ -O "${HOME}" ]]; then
    skip=()
    while read -r _ _ _ _ target _; do
      printf -v target '%b' "${target//\\/\\0}"
      [[ "${target}" == "${HOME}/"* ]] || continue
      skip+=(-path "$(sed 's/[][*?\\]/\\&/g' <<<"${target}")" -prune -o)
    done <"${AS_HOST_USER_MOUNTINFO:-/proc/self/mountinfo}"
    sudo find "${HOME}" -xdev "${skip[@]}" -user "$(id -u)" -exec chown -h 0:0 {} +
    "${mapped[@]}" sh -c "${seed}" sh true
    exec {lock}<&-
    exec "${mapped[@]}" "$0" "$@"
  fi
  exec {lock}<&-
fi
exec "${mapped[@]}" sh -c "${seed}" sh "$0" "$@"
