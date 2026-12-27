#!/usr/bin/env bash
#
# Initialize all OpenEmu Next submodules, including nested submodules.
#
# Some nested submodules (notably picodrive's platform/libpicofe and
# cpu/cyclone) are declared with git@github.com: SSH URLs. Rewrite those URLs
# to HTTPS for this command only so fresh clones work without SSH keys or
# changes to the user's global Git configuration.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

GIT_CONFIG_COUNT=1 \
GIT_CONFIG_KEY_0='url.https://github.com/.insteadOf' \
GIT_CONFIG_VALUE_0='git@github.com:' \
git submodule update --init --recursive "$@"
