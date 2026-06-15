#!/bin/bash

MANIFEST_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFEST_FILE_NAME="manifest.generated.env"

load_manifest() {
  local MANIFEST="${MANIFEST_SCRIPT_DIR}/../config/$MANIFEST_FILE_NAME"
  if [[ ! -f "${MANIFEST}" ]]; then
    echo "error: config/manifest.generated.env not found. Run './config/setup.sh' first." >&2
    exit 1
  fi
  # shellcheck source=../config/manifest.generated.env
  source "${MANIFEST}"
}
