#!/bin/bash

function docker::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(docker::get_script_dir)/log.sh"

function docker::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "docker $*" >&2
  fi

  docker "$@"
}
