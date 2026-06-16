#!/bin/bash

MANIFEST_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_manifest() {
  local MANIFEST="${MANIFEST_SCRIPT_DIR}/../config/manifest.generated.env"
  if [[ ! -f "${MANIFEST}" ]]; then
    echo "error: config/manifest.generated.env not found. Run './config/setup.sh' first." >&2
    exit 1
  fi

  source "${MANIFEST_SCRIPT_DIR}/../config/manifest.generated.env"
}
