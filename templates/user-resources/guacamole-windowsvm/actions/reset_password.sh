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
  local VM_USERNAME
  local VM_PASSWORD_SECRET_NAME
  local KEYVAULT_NAME
  AZURE_RESOURCE_ID=$(tofu::get_output_var "azure_resource_id")
  VM_USERNAME=$(tofu::get_output_var "vm_username")
  VM_PASSWORD_SECRET_NAME=$(tofu::get_output_var "vm_password_secret_name")
  KEYVAULT_NAME=$(tofu::get_output_var "keyvault_name")

  local VMSS_MSI_ID
  VMSS_MSI_ID=$(inputs::get_var "vmss_msi_id")

  az login \
    --identity \
    --client-id "$VMSS_MSI_ID" \
    --output table

  local NEW_PASSWORD
  local SECRET_VALUE

  NEW_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9_%@' </dev/urandom | head -c 16 ; echo)"
  SECRET_VALUE="$VM_USERNAME\n$NEW_PASSWORD"

  az keyvault secret set \
    --name "$VM_PASSWORD_SECRET_NAME" \
    --vault-name "$KEYVAULT_NAME" \
    --value "$SECRET_VALUE"

  az vm user update \
    --ids "$AZURE_RESOURCE_ID" \
    --username "$VM_USERNAME" \
    --password "$NEW_PASSWORD"
}

main "$@"
