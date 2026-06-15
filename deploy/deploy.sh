#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOOTSTRAP_DIR="${SCRIPT_DIR}/tofu"
COMMON_DIR="${SCRIPT_DIR}/../common"

# shellcheck source=../common/logging.sh
source "${COMMON_DIR}/logging.sh"
# shellcheck source=../common/azure.sh
source "${COMMON_DIR}/azure.sh"
# shellcheck source=../common/tofu.sh
source "${COMMON_DIR}/tofu.sh"
# shellcheck source=../common/manifest.sh
source "${COMMON_DIR}/manifest.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo_banner "deploy/deploy.sh"

  echoh1 "Loading environment variables from $MANIFEST_FILE_NAME"
  load_manifest

  : "${OPENTREID:?OPENTREID environment variable is required}"
  : "${AZURE_SUBSCRIPTION_ID:?AZURE_SUBSCRIPTION_ID environment variable is required}"
  : "${AZURE_LOCATION:?AZURE_LOCATION environment variable is required}"

  RG_NAME="rg-${OPENTREID}-deploy"
  SA_NAME="st${OPENTREID}deploy"
  CONTAINER_NAME="tfstate"
  TOFU_VARS=(
    -var="opentreid=${OPENTREID}"
    -var="azure_subscription_id=${AZURE_SUBSCRIPTION_ID}"
    -var="azure_location=${AZURE_LOCATION}"
  )

  echoh1 "Checking az cli is logged in"
  check_subscription "${AZURE_SUBSCRIPTION_ID}"

  cd "${BOOTSTRAP_DIR}"

  echoh1 "Creating Azure resources"
  create_azure_resources

  echoh1 "OpenTofu Init"
  tofu_run init "${TOFU_VARS[@]}"

  echoh1 "OpenTofu Import"
  import_resources

  echoh1 "OpenTofu Plan"
  tofu_run plan "${TOFU_VARS[@]}"

  echoh1 "OpenTofu Apply"
  tofu_run apply -auto-approve "${TOFU_VARS[@]}"

  echoh1 "Done"
}

# ── Azure resource creation ───────────────────────────────────────────────────

create_azure_resources() {
  if az_run --quiet group show --name "${RG_NAME}" --output none 2>/dev/null; then
    echoskip "[1/3] Resource group ${RG_NAME}"
  else
    echobody "[1/3] Creating resource group ${RG_NAME}..."
    az_run group create \
      --name "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --output none
  fi

  if az_run --quiet storage account show --name "${SA_NAME}" --resource-group "${RG_NAME}" --output none 2>/dev/null; then
    echoskip "[2/3] Storage account ${SA_NAME}"
  else
    echobody "[2/3] Creating storage account ${SA_NAME}..."
    az_run storage account create \
      --name "${SA_NAME}" \
      --resource-group "${RG_NAME}" \
      --location "${AZURE_LOCATION}" \
      --sku Standard_LRS \
      --require-infrastructure-encryption \
      --min-tls-version TLS1_2 \
      --allow-shared-key-access false \
      --output none
  fi

  if az_run --quiet storage container show --name "${CONTAINER_NAME}" --account-name "${SA_NAME}" --auth-mode login --output none 2>/dev/null; then
    echoskip "[3/3] State container ${CONTAINER_NAME}"
  else
    echobody "[3/3] Creating state container ${CONTAINER_NAME}..."
    az_run storage container create \
      --name "${CONTAINER_NAME}" \
      --account-name "${SA_NAME}" \
      --auth-mode login \
      --output none
  fi
}

# ── OpenTofu bootstrap ────────────────────────────────────────────────────────

import_resources() {
  if tofu_run --quiet state show "${TOFU_VARS[@]}" azurerm_resource_group.deploy; then
    echoskip "azurerm_resource_group.deploy"
  else
    tofu_run import "${TOFU_VARS[@]}" \
      azurerm_resource_group.deploy \
      "/subscriptions/${AZURE_SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}"
  fi

  if tofu_run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_account.tfstate; then
    echoskip "azurerm_storage_account.tfstate"
  else
    tofu_run import "${TOFU_VARS[@]}" \
      azurerm_storage_account.tfstate \
      "/subscriptions/${AZURE_SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}"
  fi

  if tofu_run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_container.tfstate; then
    echoskip "azurerm_storage_container.tfstate"
  else
    tofu_run import "${TOFU_VARS[@]}" \
      azurerm_storage_container.tfstate \
      "https://${SA_NAME}.blob.core.windows.net/${CONTAINER_NAME}"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main
