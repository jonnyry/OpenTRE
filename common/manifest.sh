#!/bin/bash

get_manifest_filename() {
  echo "manifest.generated.env"
}

load_manifest() {
  local SCRIPT_DIR
  local MANIFEST_FILE_NAME
  local MANIFEST
  
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  MANIFEST_FILE_NAME=$(get_manifest_filename)
  MANIFEST_REL_PATH="config/${MANIFEST_FILE_NAME}"
  MANIFEST="${SCRIPT_DIR}/../$MANIFEST_REL_PATH"

  if [[ ! -f "${MANIFEST}" ]]; then
    echo "error: ${MANIFEST_REL_PATH} not found. Run ./config/setup.sh first." >&2
    exit 1
  fi

  # shellcheck disable="SC1090"
  source "${MANIFEST}"

  while IFS= read -r line; do
    [[ "$line" =~ ^[[:space:]]*(#|$) ]] && continue
    echoprop "$line"
  done < "${MANIFEST}"  
}
