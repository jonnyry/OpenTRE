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

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  parse_args "$@"
  validate_args

  RG_NAME="rg-${OPENTREID}-deploy"
  SA_NAME="st${OPENTREID}deploy"
  CONTAINER_NAME="tfstate"
  TOFU_VARS=(
    -var="opentreid=${OPENTREID}"
    -var="subscription_id=${SUBSCRIPTION_ID}"
    -var="location=${LOCATION}"
  )

  echo_banner "deploy"
  echoh1 "Deploying OpenTRE: ${OPENTREID}"

  check_subscription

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

# ── Argument parsing ──────────────────────────────────────────────────────────

parse_args() {
  OPENTREID=""
  SUBSCRIPTION_ID=""
  LOCATION=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --opentreid)     OPENTREID="$2";       shift 2 ;;
      --subscription)  SUBSCRIPTION_ID="$2"; shift 2 ;;
      --location)      LOCATION="$2";        shift 2 ;;
      *) echo "error: unknown argument: $1" >&2; exit 1 ;;
    esac
  done
}

validate_args() {
  local missing=()
  [[ -z "${OPENTREID}"      ]] && missing+=("--opentreid")
  [[ -z "${SUBSCRIPTION_ID}" ]] && missing+=("--subscription")
  [[ -z "${LOCATION}"        ]] && missing+=("--location")

  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "error: missing required arguments: ${missing[*]}" >&2
    echo "usage: deploy.sh --opentreid <id> --subscription <id> --location <region>" >&2
    exit 1
  fi
}

# ── Azure resource creation ───────────────────────────────────────────────────

create_azure_resources() {
  if az group show --name "${RG_NAME}" --output none 2>/dev/null; then
    echoskip "[1/3] Resource group ${RG_NAME}"
  else
    echobody "[1/3] Creating resource group ${RG_NAME}..."
    az group create \
      --name "${RG_NAME}" \
      --location "${LOCATION}" \
      --output none
  fi

  if az storage account show --name "${SA_NAME}" --resource-group "${RG_NAME}" --output none 2>/dev/null; then
    echoskip "[2/3] Storage account ${SA_NAME}"
  else
    echobody "[2/3] Creating storage account ${SA_NAME}..."
    az storage account create \
      --name "${SA_NAME}" \
      --resource-group "${RG_NAME}" \
      --location "${LOCATION}" \
      --sku Standard_LRS \
      --require-infrastructure-encryption \
      --min-tls-version TLS1_2 \
      --allow-shared-key-access false \
      --output none
  fi

  if az storage container show --name "${CONTAINER_NAME}" --account-name "${SA_NAME}" --auth-mode login --output none 2>/dev/null; then
    echoskip "[3/3] State container ${CONTAINER_NAME}"
  else
    echobody "[3/3] Creating state container ${CONTAINER_NAME}..."
    az storage container create \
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
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}"
  fi

  if tofu_run --quiet state show "${TOFU_VARS[@]}" azurerm_storage_account.tfstate; then
    echoskip "azurerm_storage_account.tfstate"
  else
    tofu_run import "${TOFU_VARS[@]}" \
      azurerm_storage_account.tfstate \
      "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_NAME}/providers/Microsoft.Storage/storageAccounts/${SA_NAME}"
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

main "$@"
