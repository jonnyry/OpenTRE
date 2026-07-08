#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local TEMPLATE_YAML="/template/template.yaml"
  local BASE_TEMPLATE_YAML="/template/template.base.yaml"

  if [[ ! -f "${TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  if [[ ! -f "${BASE_TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${BASE_TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  yq -r '.inputs[].name' "${TEMPLATE_YAML}"
  yq -r '.inputs[].name' "${BASE_TEMPLATE_YAML}"

  PARAMS=$(yq -r '.inputs[].name' "${TEMPLATE_YAML}")
  PARAM_BASE=$(yq -r '.inputs[].name' "${BASE_TEMPLATE_YAML}")

  echo -e "${PARAMS}\n${PARAM_BASE}" | sort --unique
}

main "$@"
