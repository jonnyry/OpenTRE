#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/log.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {

  log::banner "docs/serve-docs.sh"

  command -v hugo >/dev/null || {
    log::error "hugo is not installed"
    exit 1
  }

  log::h1 "Serving docs locally"

  cd "${SCRIPT_DIR}"
  hugo server -D --baseURL "http://localhost:1313/"
}

main
