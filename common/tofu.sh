#!/bin/bash

tofu_run() {
  local quiet=false
  [[ "${1:-}" == "--quiet" ]] && quiet=true && shift
  echorun "tofu $*"
  if [[ "${quiet}" == "true" ]]; then
    tofu "$@" &>/dev/null
  else
    tofu "$@"
  fi
}
