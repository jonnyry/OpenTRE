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
  local VM_USERNAME
  local VM_PASSWORD_SECRET_NAME
  local KEYVAULT_NAME
  AZURE_RESOURCE_ID=$(tofu::get_output_var "azure_resource_id")
  VM_USERNAME=$(tofu::get_output_var "vm_username")
  VM_PASSWORD_SECRET_NAME=$(tofu::get_output_var "vm_password_secret_name")
  KEYVAULT_NAME=$(tofu::get_output_var "keyvault_name")

  echo "> Logging in to Azure"
  az::login

  local NEW_PASSWORD
  local SECRET_VALUE

  NEW_PASSWORD="$(LC_ALL=C tr -dc 'A-Za-z0-9_%@' < <(head -c 1024 /dev/urandom))"
  NEW_PASSWORD="${NEW_PASSWORD:0:16}"
  SECRET_VALUE="$VM_USERNAME\n$NEW_PASSWORD"

  echo "> Adding the VM password to Key Vault"
  az::run keyvault secret set \
    --name "$VM_PASSWORD_SECRET_NAME" \
    --vault-name "$KEYVAULT_NAME" \
    --value "$SECRET_VALUE"

  echo "> Updating the VM password"
  az::run vm user update \
    --ids "$AZURE_RESOURCE_ID" \
    --username "$VM_USERNAME" \
    --password "$NEW_PASSWORD"

}

main "$@"
