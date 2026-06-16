#!/bin/bash

MANIFEST_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_manifest() {
  local MANIFEST_ROOT_PATH="config/manifest.generated.env"
  local MANIFEST_REL_PATH="${MANIFEST_SCRIPT_DIR}/../${MANIFEST_ROOT_PATH}"

  if [[ ! -f "${MANIFEST}" ]]; then
    echo "error: ${MANIFEST_REL_PATH} not found. Run './config/setup.sh' first." >&2
    exit 1
  fi

  # shellcheck disable="SC1090"
  source "${MANIFEST_REL_PATH}"
}
