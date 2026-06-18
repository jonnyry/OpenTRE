#!/bin/bash

tofu::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(tofu::get_script_dir)/log.sh"


tofu::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "tofu $*" >&2
  fi

  tofu "$@"
}
