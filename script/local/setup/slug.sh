#!/usr/bin/env bash
set -euo pipefail

cd -P "$(dirname "${BASH_SOURCE[0]}")/../../.."
slug="ai_agent-$(printf '%s\n' "${PWD}" | sha256sum | cut -c1-12)"
./script/setup.sh set --local image.rule_1 "string:${slug}"
./script/setup.sh set --local project.name "${slug}"
./script/setup.sh apply
