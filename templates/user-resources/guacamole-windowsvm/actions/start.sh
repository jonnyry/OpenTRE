#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/az.sh

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  echo "> Fetching outputs from Tofu"
  tofu::tofu_outputs

  local AZURE_RESOURCE_ID
  AZURE_RESOURCE_ID=$(tofu::get_output_var "azure_resource_id")

  echo "> Logging in to Azure"
  az::login

  echo "> Starting the VM"
  az::run vm start \
    --ids "$AZURE_RESOURCE_ID" \
    --output table

}

main "$@"
