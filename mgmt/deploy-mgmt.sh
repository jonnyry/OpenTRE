#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOFU_DIR="${SCRIPT_DIR}/terraform"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-sa-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/tofu.sh"

RESOURCE_PROVIDERS=(
  "Microsoft.ContainerRegistry"
  "Microsoft.Storage"
)

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "mgmt/deploy-mgmt.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "verbose"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Ensuring resource providers are registered"
  az::register_resource_providers "${RESOURCE_PROVIDERS[@]}"

  log::h1 "Creating Azure resource group"
  create_azure_resource_group "$MGMT_RESOURCE_GROUP_NAME"

  log::h1 "Creating Azure storage account"
  create_azure_storage_account "$MGMT_RESOURCE_GROUP_NAME" "$MGMT_STORAGE_ACCOUNT_NAME"

  log::h1 "Add storage account network exception"
  sa::add_network_exception "$MGMT_STORAGE_ACCOUNT_NAME"

  log::h1 "Creating Azure storage container"
  create_azure_storage_container "$MGMT_STORAGE_ACCOUNT_NAME" "$MGMT_TFSTATE_CONTAINER_NAME"

  cd "${TOFU_DIR}"

  tofu::set_vars \
    OPENTREID \
    AZURE_TENANT_ID \
    AZURE_SUBSCRIPTION_ID \
    AZURE_LOCATION \
    MGMT_RESOURCE_GROUP_NAME \
    MGMT_STORAGE_ACCOUNT_NAME \
    MGMT_TFSTATE_CONTAINER_NAME \
    ACR_NAME

  log::h1 "OpenTofu Init"
  tofu::run_with_retry init -reconfigure

  log::h1 "OpenTofu Import"
  import_resources "$AZURE_SUBSCRIPTION_ID" "$MGMT_RESOURCE_GROUP_NAME" "$MGMT_STORAGE_ACCOUNT_NAME" "$MGMT_TFSTATE_CONTAINER_NAME"

  TS=$(date +"%s")
  local PLAN_FILE="${TS}-opentre-deploy.tfplan"

  log::h1 "OpenTofu Plan"
  tofu::run_with_retry plan -out "$PLAN_FILE"

  log::h1 "OpenTofu Apply"
  tofu::run_with_retry apply -auto-approve "$PLAN_FILE"

  rm --force "$PLAN_FILE"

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
      --default-action Allow \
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

  local STATE_LIST
  STATE_LIST=$(tofu::run state list)

  if echo "$STATE_LIST" | grep --quiet "^azurerm_resource_group\.mgmt$"; then
    log::skip "azurerm_resource_group.mgmt"
  else
    tofu::run import azurerm_resource_group.mgmt \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}"
  fi

  if echo "$STATE_LIST" | grep --quiet "^azurerm_storage_account\.tfstate$"; then
    log::skip "azurerm_storage_account.tfstate"
  else
    tofu::run import azurerm_storage_account.tfstate \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}"
  fi

  if echo "$STATE_LIST" | grep --quiet "^azurerm_storage_container\.tfstate$"; then
    log::skip "azurerm_storage_container.tfstate"
  else
    tofu::run import azurerm_storage_container.tfstate \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}/blobServices/default/containers/${CONTAINER_NAME}"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main
