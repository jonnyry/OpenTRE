#!/bin/bash

tofu::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(tofu::get_script_dir)/log.sh"

tofu::run() {
  local QUIET=false
  [[ "${1:-}" == "--quiet" ]] && QUIET=true && shift
  echorun "tofu $*"
  if [[ "${QUIET}" == "true" ]]; then
    tofu "$@" &>/dev/null
  else
    tofu "$@"
  fi
}
