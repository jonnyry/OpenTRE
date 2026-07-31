#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# install-cli.sh
#
# This script installs the Open TRE CLI by cleaning build folders
# and running the installation process.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../common/libraries/log.sh"


function main() {
  log::banner "cli/install-cli.sh"

  log::h1 "Cleaning build folders..."
  cd "${SCRIPT_DIR}"
  rm -rf build
  rm -rf opentre_cli.egg-info

  log::h1 "Installing Open TRE CLI..."
  pip install . --break-system-packages

  log::h1 "Done"
}

main "$@"
