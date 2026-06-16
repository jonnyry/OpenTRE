#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOTSTRAP_DIR="${SCRIPT_DIR}/tofu"

source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/tofu.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "deploy/deploy.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

  local REQUIRED_VARS=(
    OPENTREID
    AZURE_SUBSCRIPTION_ID
    AZURE_LOCATION
  )

  manifest::require_vars "${REQUIRED_VARS[@]}"

  RG_NAME="rg-${OPENTREID}-deploy"
  SA_NAME="st${OPENTREID}deploy"
  CONTAINER_NAME="tfstate"
  TOFU_VARS=(
    -var="opentreid=${OPENTREID}"
    -var="azure_subscription_id=${AZURE_SUBSCRIPTION_ID}"
    -var="azure_location=${AZURE_LOCATION}"
  )

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  cd "${BOOTSTRAP_DIR}"

  log::h1 "Creating Azure resources"
  create_azure_resources

  log::h1 "OpenTofu Init"
  tofu::run init "${TOFU_VARS[@]}"

  log::h1 "OpenTofu Import"
  import_resources

  log::h1 "OpenTofu Plan"
  tofu::run plan "${TOFU_VARS[@]}"

  log::h1 "OpenTofu Apply"
  tofu::run apply -auto-approve "${TOFU_VARS[@]}"

  log::h1 "Done"
}

# ── Azure resource creation ───────────────────────────────────────────────────

create_azure_resources() {
  if az::run --quiet group show --name "${RG_NAME}" --output none 2>/dev/null; then
    log::skip "[1/3] Resource group ${RG_NAME}"
  else
    log::body "[1/3] Creating resource group ${RG_NAME}..."
    az::run group create \
      --name "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --output none
  fi

  if az::run --quiet storage account show --name "${SA_NAME}" --resource-group "${RG_NAME}" --output none 2>/dev/null; then
    log::skip "[2/3] Storage account ${SA_NAME}"
  else
    log::body "[2/3] Creating storage account ${SA_NAME}..."
    az::run storage account create \
      --name "${SA_NAME}" \
      --resource-group "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --sku Standard_LRS \
      --require-infrastructure-encryption \
      --min-tls-version TLS1_2 \
      --allow-shared-key-access false \
      --output none
  fi

  if az::run --quiet storage container show --name "${CONTAINER_NAME}" --account-name "${SA_NAME}" --auth-mode login --output none 2>/dev/null; then
    log::skip "[3/3] State container ${CONTAINER_NAME}"
  else
    log::body "[3/3] Creating state container ${CONTAINER_NAME}..."
    az::run storage container create \
      --name "${CONTAINER_NAME}" \
      --account-name "${SA_NAME}" \
      --auth-mode login \
      --output none
  fi
}

# ── OpenTofu bootstrap ────────────────────────────────────────────────────────

import_resources() {
  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_resource_group.deploy; then
    log::skip "azurerm_resource_group.deploy"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_resource_group.deploy \
      "/subscriptions/${AZURE_SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}"
  fi

  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_account.tfstate; then
    log::skip "azurerm_storage_account.tfstate"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_storage_account.tfstate \
      "/subscriptions/${AZURE_SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}"
  fi

  if tofu::run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_container.tfstate; then
    log::skip "azurerm_storage_container.tfstate"
  else
    tofu::run import "${TOFU_VARS[@]}" \
      azurerm_storage_container.tfstate \
      "https://${SA_NAME}.blob.core.windows.net/${CONTAINER_NAME}"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main
