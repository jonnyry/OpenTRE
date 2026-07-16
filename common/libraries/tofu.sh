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

# Retries a tofu::run invocation on failure, since "tofu init" can
# transiently fail against the Azure blob backend (e.g. "unexpected EOF").
function tofu::run_with_retry() {
  local MAX_ATTEMPTS=3
  local DELAY_SECONDS=5
  local ATTEMPT=1

  until tofu::run "$@"; do
    if [[ "${ATTEMPT}" -ge "${MAX_ATTEMPTS}" ]]; then
      log::error "tofu $* failed after ${ATTEMPT} attempts"
      return 1
    fi
    log::error "tofu $* failed (attempt ${ATTEMPT}/${MAX_ATTEMPTS}), retrying in ${DELAY_SECONDS}s..."
    sleep "${DELAY_SECONDS}"
    ATTEMPT=$((ATTEMPT + 1))
  done
}
