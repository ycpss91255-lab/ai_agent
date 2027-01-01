#!/usr/bin/env bash

state=.
if [[ -n "${AI_AGENT_PROFILE:-}" ]]; then state="data/profile/${AI_AGENT_PROFILE}"; fi
mount_user="$(sed -n 's/^USER_NAME=//p' "${state}/.env.generated" 2>/dev/null || true)"
container_home() { printf "/home/%s\n" "${mount_user:-$(id -un)}"; }
mount_path() {
  local path="$1"
  path="${path//'${USER_NAME}'/${mount_home#/home/}}"
  path="${path//'${HOME}'/${HOME}}"
  while [[ "${path}" == */ && "${path}" != / ]]; do path="${path%/}"; done
  printf '%s\n' "${path}"
}
