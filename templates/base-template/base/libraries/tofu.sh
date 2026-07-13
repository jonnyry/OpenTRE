#!/bin/bash

_OUTPUTS_FILE="/outputs/outputs.json"

function tofu::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(tofu::get_script_dir)/inputs.sh"

function tofu::inject_inputs_as_tf_vars() {
  inputs::inject_inputs_as_tf_vars
}

function tofu::tofu_apply() {
  tofu::_initialise_tofu

  local TRE_ID
  local TRE_RESOURCE_ID
  TRE_ID=$(inputs::get_base_var "tre_id")
  TRE_RESOURCE_ID=$(inputs::get_base_var "tre_resource_id")

  TS=$(date +"%s")
  local PLAN_FILE="${TS}-${TRE_ID}-${TRE_RESOURCE_ID}.tfplan"

  tofu plan -out "$PLAN_FILE"

  tofu apply -auto-approve "$PLAN_FILE"

  rm --force "$PLAN_FILE"

  tofu output -json-into="${_OUTPUTS_FILE}"
}

function tofu::tofu_outputs() {
  tofu::_initialise_tofu

  tofu output -json-into="${_OUTPUTS_FILE}"
}

function tofu::tofu_destroy() {
  tofu::_initialise_tofu

  tofu destroy -auto-approve
}

function tofu::remove_vm_extensions_from_state() {
  tofu::_initialise_tofu

  local EXTENSION_ADDRESSES
  if ! EXTENSION_ADDRESSES=$(tofu state list 2>/dev/null | grep "^azurerm_virtual_machine_extension\."); then
    return 0
  fi

  local ADDRESS
  while IFS= read -r ADDRESS; do
    echo "Removing ${ADDRESS} from state so the VM can be destroyed while stopped"
    tofu state rm "${ADDRESS}"
  done <<< "${EXTENSION_ADDRESSES}"
}

function tofu::get_output_var() {
  local KEY="${1:?KEY not set}"

  if [[ ! -f "${_OUTPUTS_FILE}" ]]; then
    echo "Error: Outputs file ${_OUTPUTS_FILE} does not exist." >&2
    exit 1
  fi

  local VALUE
  VALUE=$(jq -r --arg key "${KEY}" '.[$key].value' "${_OUTPUTS_FILE}")

  if [[ "${VALUE}" == "null" ]]; then
    echo "Error: Output variable ${KEY} not found in ${_OUTPUTS_FILE}." >&2
    exit 1
  fi

  if [[ -z "${VALUE}" ]]; then
    echo "Error: Output variable ${KEY} has an empty value in ${_OUTPUTS_FILE}." >&2
    exit 1
  fi

  echo "${VALUE}"
}

function tofu::_initialise_authentication(){
  local AZURE_TENANT_ID
  local AZURE_SUBSCRIPTION_ID
  local VMSS_MSI_ID

  AZURE_TENANT_ID=$(inputs::get_base_var "azure_tenant_id")
  AZURE_SUBSCRIPTION_ID=$(inputs::get_base_var "azure_subscription_id")
  VMSS_MSI_ID=$(inputs::get_base_var "vmss_msi_id")

  export TF_CLI_CONFIG_FILE="/template/terraform/.tofurc"
  export ARM_TENANT_ID="${AZURE_TENANT_ID}"
  export ARM_SUBSCRIPTION_ID="${AZURE_SUBSCRIPTION_ID}"
  export ARM_CLIENT_ID="${VMSS_MSI_ID}"
  export ARM_USE_MSI="true"
}

function tofu::_initialise_tofu() {
  cd /template/terraform || exit 1

  tofu::_initialise_authentication

  local TEMPLATE_NAME
  local TRE_RESOURCE_ID
  local MGMT_RESOURCE_GROUP_NAME
  local MGMT_STORAGE_ACCOUNT_NAME
  local MGMT_TFSTATE_CONTAINER_NAME

  TEMPLATE_NAME=$(inputs::get_base_var "template_name")
  TRE_RESOURCE_ID=$(inputs::get_base_var "tre_resource_id")
  MGMT_RESOURCE_GROUP_NAME=$(inputs::get_base_var "mgmt_resource_group_name")
  MGMT_STORAGE_ACCOUNT_NAME=$(inputs::get_base_var "mgmt_storage_account_name")
  MGMT_TFSTATE_CONTAINER_NAME=$(inputs::get_base_var "mgmt_tfstate_container_name")

  tofu init \
    -backend-config="resource_group_name=${MGMT_RESOURCE_GROUP_NAME}" \
    -backend-config="storage_account_name=${MGMT_STORAGE_ACCOUNT_NAME}" \
    -backend-config="container_name=${MGMT_TFSTATE_CONTAINER_NAME}" \
    -backend-config="key=${TEMPLATE_NAME}-${TRE_RESOURCE_ID}.tfstate" \
    -backend-config="use_azuread_auth=true"
}
