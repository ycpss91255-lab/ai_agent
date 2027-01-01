#!/usr/bin/env bash
set -euo pipefail

fail() { echo "docker-data: $*" >&2; exit 1; }
if [[ "$1" == start ]]; then
  exec /usr/local/lib/base/entrypoint.sh /usr/local/bin/docker-data "${@:2}"
fi
cd /var/lib/docker
mountpoint -q . || fail "missing /var/lib/docker mount"
exec 9<.
flock -n 9 || fail "directory already in use by another Docker daemon"
marker=.ai-agent-docker
[[ -f "${marker}" && ! -L "${marker}" && "$(<"${marker}")" == "$2" ]] || fail "missing or invalid directory marker"
case "$1" in
  clean)
    find . -xdev -mindepth 1 ! -path "./${marker}" -delete
    chmod 0700 .
    chown --reference="${marker}" .
    ;;
  daemon)
    shift 2
    probe="$(mktemp -d /var/lib/docker/.probe.XXXXXXXX)"
    mkdir "${probe}"/{lower,upper,work,merged}
    if ! mount -t overlay overlay -o "lowerdir=${probe}/lower,upperdir=${probe}/upper,workdir=${probe}/work" "${probe}/merged"; then
      rm -rf -- "${probe}"
      fail "overlay2 cannot mount on $(stat -f -c %T .); choose a local filesystem that supports overlay2"
    fi
    umount "${probe}/merged"
    if ! mount --rbind "${probe}/lower" "${probe}/merged" ||
       ! mount -o remount,bind,ro "${probe}/lower" "${probe}/merged"; then
      if mountpoint -q "${probe}/merged"; then umount "${probe}/merged"; fi
      rm -rf -- "${probe}"
      fail "BuildKit cannot create a read-only bind mount here; choose a local filesystem without mount restrictions"
    fi
    umount "${probe}/merged"
    rm -rf -- "${probe}"
    dockerd --storage-driver=overlay2 "$@"
    ;;
  *) fail "unknown operation" ;;
esac
