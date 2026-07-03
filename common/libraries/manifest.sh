#!/bin/bash

function manifest::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(manifest::get_script_dir)/log.sh"

function manifest::get_manifest_filename() {
  echo "manifest.generated.env"
}

function manifest::load_manifest() {
  local SCRIPT_DIR
  local MANIFEST_FILE_NAME
  local MANIFEST

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  MANIFEST_FILE_NAME=$(manifest::get_manifest_filename)
  MANIFEST_REL_PATH="config/${MANIFEST_FILE_NAME}"
  MANIFEST="${SCRIPT_DIR}/../../$MANIFEST_REL_PATH"

  if [[ ! -f "${MANIFEST}" ]]; then
    echo "error: ${MANIFEST_REL_PATH} not found. Run ./config/apply-config.sh first." >&2
    exit 1
  fi

  # shellcheck disable="SC1090"
  source "${MANIFEST}"

  local LINE

  while IFS= read -r LINE; do
    [[ "$LINE" =~ ^[[:space:]]*(#|$) ]] && continue
    if [[ "$LINE" =~ ^([^=]*SECRET[^=]*)= ]]; then
      log::prop "${BASH_REMATCH[1]}=[REDACTED]"
    else
      log::prop "$LINE"
    fi
  done < "${MANIFEST}"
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
