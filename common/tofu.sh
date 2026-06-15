#!/bin/bash
# shellcheck source-path=SCRIPTDIR

TOFU_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${TOFU_SCRIPT_DIR}/logging.sh"

tofu_run() {
  local QUIET=false
  [[ "${1:-}" == "--quiet" ]] && QUIET=true && shift
  echorun "tofu $*"
  if [[ "${QUIET}" == "true" ]]; then
    tofu "$@" &>/dev/null
  else
    tofu "$@"
  fi
}
