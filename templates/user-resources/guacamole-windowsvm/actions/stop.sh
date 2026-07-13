#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/inputs.sh

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  tofu::tofu_outputs

  local AZURE_RESOURCE_ID
  AZURE_RESOURCE_ID=$(tofu::get_output_var "azure_resource_id")

  local VMSS_MSI_ID
  VMSS_MSI_ID=$(inputs::get_var "vmss_msi_id")

  az login --identity --client-id "$VMSS_MSI_ID" --output table

  az vm deallocate --ids "$AZURE_RESOURCE_ID" --output table
}

main "$@"
