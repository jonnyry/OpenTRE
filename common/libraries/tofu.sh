#!/bin/bash

tofu::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(tofu::get_script_dir)/log.sh"


tofu::set_vars() {
  log::h2 "Injecting OpenTofu variables"
  for var_name in "$@"; do
    local tf_var="TF_VAR_${var_name,,}"
    export "${tf_var}=${!var_name}"
    log::prop "  ${tf_var}=${!var_name}"
  done
}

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
