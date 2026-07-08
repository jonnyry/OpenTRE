#!/bin/bash

function main() {

  echo "-------------------------------------------"
  echo "install.sh running, env vars:"
  printenv
  echo "-------------------------------------------"

  cd /template/terraform || exit 1

  # set up TF azurerm authentication vars
  export ARM_TENANT_ID="$AZURE_TENANT_ID"
  export ARM_SUBSCRIPTION_ID="$AZURE_SUBSCRIPTION_ID"
  export ARM_CLIENT_ID="$VM_MSI_ID"
  export ARM_USE_MSI="true"

  # set up TF backend
  tofu init \
    -backend-config="resource_group_name=${MGMT_RESOURCE_GROUP_NAME}" \
    -backend-config="storage_account_name=${MGMT_STORAGE_ACCOUNT_NAME}" \
    -backend-config="container_name=${MGMT_TFSTATE_CONTAINER_NAME}" \
    -backend-config="key=${TRE_ID}-ws-${TRE_RESOURCE_ID}" \
    -backend-config="use_azuread_auth=true" \
    -reconfigure


  TS=$(date +"%s")
  local PLAN_FILE="${TS}-opentre-core.tfplan"

  echo "OpenTofu Plan"
  tofu plan -out "$PLAN_FILE"

}

main "$@"
