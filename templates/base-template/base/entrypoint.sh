#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local TEMPLATE_ACTION="${1:?TEMPLATE_ACTION not set}"   # install | upgrade | uninstall | <custom>

  echo "Received template action: ${TEMPLATE_ACTION}" >&2

  local ACTION_SCRIPT="/template/actions/${TEMPLATE_ACTION}.sh"

  echo "Executing template action script: ${ACTION_SCRIPT}" >&2

  if [[ ! -f "${ACTION_SCRIPT}" ]]; then
    echo "Error: Template action script ${ACTION_SCRIPT} does not exist." >&2
    exit 1
  fi

  exec "${ACTION_SCRIPT}"
}

main "$@"
