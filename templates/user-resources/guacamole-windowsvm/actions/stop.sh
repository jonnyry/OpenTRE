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

  echo "> Deallocating the VM"
  az::run vm deallocate \
    --ids "$AZURE_RESOURCE_ID" \
    --output table

}

function delete_vm_extensions() {
  # https://github.com/hashicorp/terraform-provider-azurerm/issues/6098

  echo "delete vm extensions"

  # local MGMT_RESOURCE_GROUP_NAME=$1
  # local MGMT_STORAGE_ACCOUNT_NAME=$2
  # local TF_STATE_CONTAINER_NAME=$3
  # local ID=$4

  # pushd terraform

  # terraform init -input=false -backend=true \
  #     -backend-config="resource_group_name=${MGMT_RESOURCE_GROUP_NAME}" \
  #     -backend-config="storage_account_name=${MGMT_STORAGE_ACCOUNT_NAME}" \
  #     -backend-config="container_name=${TF_STATE_CONTAINER_NAME}" \
  #     -backend-config="key=${ID}"

  # echo "Running terraform state list"
  # tf_state_list="$(terraform state list)"
  # echo "State list result: ${tf_state_list}"

  # # The [[ $? == 1 ]] part is here because grep will exit with code 1 if there are no matches,
  # # which will fail the script because of set -o errexit setting.
  # echo "${tf_state_list}" | { grep "azurerm_virtual_machine_extension." || [[ $? == 1 ]]; } | xargs -r terraform state rm
  # echo "Script finished"
  # popd

}

main "$@"
