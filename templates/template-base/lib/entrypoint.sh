#!/bin/bash
set -euo pipefail

ACTION="${1:-install}"   # install | upgrade | uninstall | <custom>
BUNDLE_DIR="${BUNDLE_DIR:-/bundle}"


exec "${BUNDLE_DIR}/scripts/${ACTION}.sh"