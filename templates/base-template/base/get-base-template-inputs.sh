#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local BASE_TEMPLATE_YAML="/template/template.base.yaml"

  if [[ ! -f "${BASE_TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${BASE_TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  yq -r '.inputs[].name' "${BASE_TEMPLATE_YAML}" | sort --unique
}

main "$@"
