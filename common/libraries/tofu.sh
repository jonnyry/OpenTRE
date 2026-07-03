#!/bin/bash

function tofu::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(tofu::get_script_dir)/log.sh"


function tofu::set_vars() {
  log::h2 "Injecting OpenTofu variables"
  for VAR_NAME in "$@"; do
    local TF_VAR="TF_VAR_${VAR_NAME,,}"
    export "${TF_VAR}=${!VAR_NAME}"
    log::prop "  ${TF_VAR}=${!VAR_NAME}"
  done
}

function tofu::run() {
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
