#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

function main() {
  local ACTION="${1:?ACTION not set}"   # install | upgrade | uninstall | <custom>

  echo "Running entrypoint.sh"

  echo "  Received template action: ${ACTION}"

  local ACTION_SCRIPT="/template/actions/${ACTION}.sh"

  echo "  Executing template action script: ${ACTION_SCRIPT}"

  if [[ ! -f "${ACTION_SCRIPT}" ]]; then
    echo "Error: Template action script ${ACTION_SCRIPT} does not exist."
    exit 1
  fi

  echo "  Received TRE environment variables:"
  while IFS='=' read -r name value; do
      stripped="${name#TRE_VAR_}"
      export "$stripped=TF_VAR_$value"
      unset "$name"
      echo "    $stripped=value"
  done < <(printenv | grep ^TRE_VAR_)

  exec "${ACTION_SCRIPT}"
}

main "$@"
