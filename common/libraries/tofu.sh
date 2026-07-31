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

function tofu::run_with_retry() {
  local -
  set -o pipefail

  local MAX_ATTEMPTS=5
  local DELAY_SECONDS=5
  local TMPFILE
  TMPFILE=$(mktemp)

  local RETRYABLE_PATTERNS=(
    "error reading azure blob: unexpected EOF"
    "Client.Timeout or context cancellation while reading body"
    "could not query provider registry"
    "Could not resolve provider"
    "Error: Encountered an error whilst ensuring Resource Providers are registered."
  )

  local ATTEMPT
  for ATTEMPT in $(seq 1 "${MAX_ATTEMPTS}"); do

    if tofu::run "$@" 2>&1 | tee "${TMPFILE}"; then
      rm -f "${TMPFILE}"
      return 0
    fi

    local RETRYABLE=false
    local PATTERN
    for PATTERN in "${RETRYABLE_PATTERNS[@]}"; do
      if grep -qF "${PATTERN}" "${TMPFILE}"; then
        RETRYABLE=true
        break
      fi
    done

    if [[ "${RETRYABLE}" == false ]]; then
      log::error "tofu $* failed with non-retryable error"
      rm -f "${TMPFILE}"
      return 1
    fi

    if [[ "${ATTEMPT}" -ge "${MAX_ATTEMPTS}" ]]; then
      log::error "tofu $* failed after ${ATTEMPT} attempts"
      rm -f "${TMPFILE}"
      return 1
    fi

    log::error "tofu $* failed with transient error (attempt ${ATTEMPT}/${MAX_ATTEMPTS}), retrying in ${DELAY_SECONDS}s..."
    sleep "${DELAY_SECONDS}"
  done

  rm -f "${TMPFILE}"
}
