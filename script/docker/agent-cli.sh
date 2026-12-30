#!/usr/bin/env bash
set -euo pipefail
exec as-host-user "/usr/local/bin/$(basename "$0")" "$@"
