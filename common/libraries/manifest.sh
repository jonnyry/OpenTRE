#!/bin/bash

function manifest::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(manifest::get_script_dir)/log.sh"
source "$(manifest::get_script_dir)/opentre.sh"


function manifest::get_manifest_filename() {
  echo "manifest.generated.env"
}

function manifest::load_manifest() {
  local TERSE="${1:-}"
  local SCRIPT_DIR
  local MANIFEST_FILE_NAME
  local MANIFEST

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  MANIFEST_FILE_NAME=$(manifest::get_manifest_filename)
  MANIFEST_REL_PATH="config/${MANIFEST_FILE_NAME}"
  MANIFEST="${SCRIPT_DIR}/../../$MANIFEST_REL_PATH"

  if [[ ! -f "${MANIFEST}" ]]; then
    log::error "Manifest ${MANIFEST_REL_PATH} not found. Please run 'make setup' to generate the manifest." >&2
    exit 1
  fi

  # Note: the shellcheck source is a intentionally blank version of the manifest
  # purely for the purpose of shellcheck validation of the manifest.sh library.
  # The real version of the manifest is loaded at runtime.
  #
  # shellcheck source=../../config/schema/manifest.shellcheck.env
  source "${MANIFEST}"

  if [[ "${TERSE}" == "terse" ]]; then
    local VAR_COUNT
    VAR_COUNT=$(grep -cvE '^[[:space:]]*(#|$)' "${MANIFEST}")
    log::prop "${VAR_COUNT} variables imported"
  else

    log::h2 "Loading variables from manifest"

    local LINE

    while IFS= read -r LINE; do
      [[ "$LINE" =~ ^[[:space:]]*(#|$) ]] && continue
      if [[ "$LINE" =~ ^([^=]*SECRET[^=]*)= ]]; then
        log::prop "${BASH_REMATCH[1]}=[REDACTED]"
      else
        log::prop "$LINE"
    fi
    done < "${MANIFEST}"
  fi

  manifest::_load_derived_vars "${TERSE}"
}

function manifest::require_var() {
  local NAME="$1"

  if [[ -z "${!NAME+x}" ]]; then
    echo "error: ${NAME} environment variable is required" >&2
    exit 1
  fi
}

function manifest::require_vars() {
  local VAR

  for VAR in "$@"; do
    manifest::require_var "$VAR"
  done
}

function manifest::_load_derived_vars() {
  local TERSE="${1:-}"

  manifest::require_vars \
    "OPENTREID" \
    "AZURE_LOCATION"

  local -A DERIVED_VARS
  opentre::get_derived_vars "${OPENTREID}" "${AZURE_LOCATION}" DERIVED_VARS

  local KEY
  for KEY in "${!DERIVED_VARS[@]}"; do
    declare -g "$KEY=${DERIVED_VARS[$KEY]}"
  done

  if [[ "${TERSE}" == "terse" ]]; then
    log::prop "${#DERIVED_VARS[@]} derived variables imported"
    return 0
  else

    log::h2 "Setting derived variables"

    local KEY
    for KEY in "${!DERIVED_VARS[@]}"; do
      log::prop "${KEY}=${DERIVED_VARS[$KEY]}"
    done
  fi
}
