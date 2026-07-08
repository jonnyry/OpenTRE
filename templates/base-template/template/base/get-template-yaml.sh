#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local TEMPLATE_YAML="/template/template.yaml"

  if [[ ! -f "${TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  cat "${TEMPLATE_YAML}"
}

main "$@"
