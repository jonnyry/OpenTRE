#!/bin/bash

function npm::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(npm::get_script_dir)/log.sh"

function npm::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "npm $*" >&2
  fi

  npm "$@"
}
