#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local TEMPLATE_YAML="/template/template.yaml"
  local ROOT_TEMPLATE_YAML="/template/root/root-template.yaml"

  if [[ ! -f "${TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  if [[ ! -f "${ROOT_TEMPLATE_YAML}" ]]; then
    echo "Error: Template YAML file ${ROOT_TEMPLATE_YAML} does not exist." >&2
    exit 1
  fi

  yq -r '.inputs[].name' "${TEMPLATE_YAML}"
  yq -r '.inputs[].name' "${ROOT_TEMPLATE_YAML}"

  PARAMS=$(yq -r '.inputs[].name' "${TEMPLATE_YAML}")
  PARAM_ROOT=$(yq -r '.inputs[].name' "${ROOT_TEMPLATE_YAML}")

  echo -e "${PARAMS}\n${PARAM_ROOT}" | sort --unique
}

main "$@"
