#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  TEMPLATE_ACTION="${1:?TEMPLATE_ACTION not set}"   # install | upgrade | uninstall | <custom>

  echo "Received template action: ${TEMPLATE_ACTION}"

  ACTION_SCRIPT="/template/actions/${TEMPLATE_ACTION}.sh"

  echo "Executing template action script: ${ACTION_SCRIPT}"

  if [[ ! -f "${ACTION_SCRIPT}" ]]; then
    echo "Error: Template action script ${ACTION_SCRIPT} does not exist."
    exit 1
  fi

  exec "${ACTION_SCRIPT}"
}

main "$@"
