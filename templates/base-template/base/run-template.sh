#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

_SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
_SOURCE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${_SOURCE_DIR}/libraries/inputs.sh"


function main() {
  local ACTION="${1:?ACTION not set}"

  local ACTION_SCRIPT="/template/actions/${ACTION}.sh"

  echo "Running $_SCRIPT_NAME"
  echo "  Received template action: ${ACTION}"
  echo "  Executing template action script: ${ACTION_SCRIPT}"

  check_action
  inputs::check_base_inputs_exist
  inputs::check_inputs_exist

  $ACTION_SCRIPT
}

function check_action() {
  if [[ ! -f "${ACTION_SCRIPT}" ]]; then
    echo "Error: Template action script ${ACTION_SCRIPT} does not exist."
    exit 1
  fi
}

main "$@"
