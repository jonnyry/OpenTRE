#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOTSTRAP_DIR="${SCRIPT_DIR}/tofu"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-sa-add-ip-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/tofu.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "deploy/deploy.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  cd "${BOOTSTRAP_DIR}"

  log::h1 "Creating Azure resource group"
  create_azure_resource_group "$DEPLOY_RESOURCE_GROUP_NAME"

  log::h1 "Creating Azure storage account"
  create_azure_storage_account "$DEPLOY_RESOURCE_GROUP_NAME" "$DEPLOY_STORAGE_ACCOUNT_NAME"

  log::h1 "Add storage account deployment IP exception"
  sa::add_ip_exception "$DEPLOY_STORAGE_ACCOUNT_NAME"

  log::h1 "Creating Azure storage container"
  create_azure_storage_container "$DEPLOY_STORAGE_ACCOUNT_NAME" "$DEPLOY_TFSTATE_CONTAINER_NAME"

  TOFU_VARS=(
    -var="opentreid=${OPENTREID}"
    -var="azure_subscription_id=${AZURE_SUBSCRIPTION_ID}"
    -var="azure_location=${AZURE_LOCATION}"
    -var="deploy_resource_group_name=${DEPLOY_RESOURCE_GROUP_NAME}"
    -var="deploy_storage_account_name=${DEPLOY_STORAGE_ACCOUNT_NAME}"
    -var="deploy_tfstate_container_name=${DEPLOY_TFSTATE_CONTAINER_NAME}"
    -var="acr_name=${ACR_NAME}"
  )

  log::h1 "OpenTofu Init"
  tofu::run init "${TOFU_VARS[@]}"

  log::h1 "OpenTofu Import"
  import_resources "$AZURE_SUBSCRIPTION_ID" "$DEPLOY_RESOURCE_GROUP_NAME" "$DEPLOY_STORAGE_ACCOUNT_NAME" "$DEPLOY_TFSTATE_CONTAINER_NAME"

  TS=$(date +"%s")
  local PLAN_FILE="${TS}-opentre-deploy.tfplan"

  log::h1 "OpenTofu Plan"
  tofu::run plan -out "$PLAN_FILE" "${TOFU_VARS[@]}"

  log::h1 "OpenTofu Apply"
  tofu::run apply -auto-approve "${TOFU_VARS[@]}" "$PLAN_FILE"

  log::h1 "Done"
}

# ── Azure resource creation ───────────────────────────────────────────────────

create_azure_resource_group() {
  local RG_NAME="${1:?RG_NAME not set}"
  
  if az::run --quiet group show --name "${RG_NAME}" --output none 2>/dev/null; then
    log::skip "Resource group ${RG_NAME}"
  else
    log::body "Creating resource group ${RG_NAME}..."
    az::run group create \
      --name "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --output none
  fi
}

create_azure_storage_account() {
  local RG_NAME="${1:?RG_NAME not set}"
  local SA_NAME="${2:?SA_NAME not set}"

  if az::run --quiet storage account show --name "${SA_NAME}" --resource-group "${RG_NAME}" --output none 2>/dev/null; then
    log::skip "Storage account ${SA_NAME}"
  else
    log::body "Creating storage account ${SA_NAME}..."
    az::run storage account create \
      --name "${SA_NAME}" \
      --resource-group "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --sku Standard_LRS \
      --require-infrastructure-encryption \
      --min-tls-version TLS1_2 \
      --allow-shared-key-access false \
      --public-network-access Enabled \
      --default-action Deny \
      --output none
  fi
}

create_azure_storage_container() {
  local SA_NAME="${1:?SA_NAME not set}"
  local CONTAINER_NAME="${2:?CONTAINER_NAME not set}"

  if az::run --quiet storage container show --name "${CONTAINER_NAME}" --account-name "${SA_NAME}" --auth-mode login --output none 2>/dev/null; then
    log::skip "State container ${CONTAINER_NAME}"
  else
    log::body "Creating state container ${CONTAINER_NAME}..."
    az::run storage container create \
      --name "${CONTAINER_NAME}" \
      --account-name "${SA_NAME}" \
      --auth-mode login \
      --output none
  fi
}

# ── OpenTofu bootstrap ────────────────────────────────────────────────────────

import_resources() {
  local SUBSCRIPTION_ID="${1:?SUBSCRIPTION_ID not set}"
  local RG_NAME="${2:?RG_NAME not set}"
  local SA_NAME="${3:?SA_NAME not set}"
  local CONTAINER_NAME="${4:?CONTAINER_NAME not set}"

  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_resource_group.deploy > /dev/null 2>&1; then
    log::skip "azurerm_resource_group.deploy"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_resource_group.deploy \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}"
  fi

  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_account.tfstate > /dev/null 2>&1; then
    log::skip "azurerm_storage_account.tfstate"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_storage_account.tfstate \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}"
  fi

  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_container.tfstate > /dev/null 2>&1; then
    log::skip "azurerm_storage_container.tfstate"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_storage_container.tfstate \
      "https://${SA_NAME}.blob.core.windows.net/${CONTAINER_NAME}"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main
