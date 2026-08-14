#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOFU_DIR="${SCRIPT_DIR}/terraform"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-kv-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/az-sa-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/db.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/services.sh"
source "${SCRIPT_DIR}/../common/libraries/tofu.sh"

RESOURCE_PROVIDERS=(
  "Microsoft.AlertsManagement"
  "Microsoft.Compute"
  "Microsoft.ContainerRegistry"
  "Microsoft.DBforMySQL"
  "Microsoft.DBforPostgreSQL"
  "Microsoft.DevTestLab"
  "Microsoft.EventGrid"
  "Microsoft.GuestConfiguration"
  "Microsoft.Insights"
  "Microsoft.KeyVault"
  "Microsoft.ManagedIdentity"
  "Microsoft.Network"
  "Microsoft.OperationalInsights"
  "Microsoft.RecoveryServices"
  "Microsoft.Security"
  "Microsoft.Storage"
  "Microsoft.Sql"
  "Microsoft.Web"
)

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "core/deploy-core.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "verbose"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Ensuring resource providers are registered"
  az::register_resource_providers "${RESOURCE_PROVIDERS[@]}"
  az::register_encryption_at_host_feature

  log::h1 "Add storage account network exception"
  sa::add_network_exception "$MGMT_STORAGE_ACCOUNT_NAME"

  log::h1 "Add key vault network exception"
  kv::add_network_exception "$CORE_KEYVAULT_NAME"

  log::h1 "Determining minimum DB schema versions to pass to the API"
  local OPENTRE_DB_SCHEMA_VERSION
  local OPENTRE_QUEUE_DB_SCHEMA_VERSION

  OPENTRE_DB_SCHEMA_VERSION=$(db::get_latest_schema_version "$OPENTRE_DB_NAME")
  OPENTRE_QUEUE_DB_SCHEMA_VERSION=$(db::get_latest_schema_version "$OPENTRE_QUEUE_DB_NAME")

  log::body "OPENTRE_DB_SCHEMA_VERSION=${OPENTRE_DB_SCHEMA_VERSION}"
  log::body "OPENTRE_QUEUE_DB_SCHEMA_VERSION=${OPENTRE_QUEUE_DB_SCHEMA_VERSION}"

  log::h1 "Determining service versions to pass to OpenTofu"
  local API_VERSION
  local AIRLOCK_PROCESSOR_VERSION
  local RESOURCE_PROCESSOR_VERSION

  API_VERSION=$(services::get_version "api")
  AIRLOCK_PROCESSOR_VERSION=$(services::get_version "airlock-processor")
  RESOURCE_PROCESSOR_VERSION=$(services::get_version "resource-processor")

  log::body "API_VERSION=${API_VERSION}"
  log::body "AIRLOCK_PROCESSOR_VERSION=${AIRLOCK_PROCESSOR_VERSION}"
  log::body "RESOURCE_PROCESSOR_VERSION=${RESOURCE_PROCESSOR_VERSION}"

  cd "${TOFU_DIR}"

  tofu::set_vars \
    OPENTREID \
    AZURE_TENANT_ID \
    AZURE_SUBSCRIPTION_ID \
    AZURE_LOCATION \
    MGMT_RESOURCE_GROUP_NAME \
    MGMT_STORAGE_ACCOUNT_NAME \
    MGMT_TFSTATE_CONTAINER_NAME \
    ACR_NAME \
    CORE_RESOURCE_GROUP_NAME \
    CORE_KEYVAULT_NAME \
    CORE_APP_GATEWAY_NAME \
    WEB_STORAGE_ACCOUNT_NAME \
    POSTGRES_SERVER_NAME \
    OPENTRE_DB_NAME \
    OPENTRE_DB_SCHEMA_VERSION \
    OPENTRE_QUEUE_DB_NAME \
    OPENTRE_QUEUE_DB_SCHEMA_VERSION \
    TRE_ADDRESS_SPACE \
    CORE_ADDRESS_SPACE \
    APP_GATEWAY_SKU \
    FIREWALL_SKU \
    RESOURCE_PROCESSOR_VMSS_SKU \
    CORE_APP_SERVICE_PLAN_SKU \
    AIRLOCK_APP_SERVICE_PLAN_SKU \
    POSTGRES_SKU \
    ENABLE_AIRLOCK_MALWARE_SCANNING \
    DEPLOY_BASTION \
    BASTION_SKU \
    AUTO_GRANT_WORKSPACE_CONSENT \
    USER_MANAGEMENT_ENABLED \
    API_IDENTITY_NAME \
    RP_IDENTITY_NAME \
    API_CLIENT_ID \
    API_CLIENT_SECRET \
    UI_CLIENT_ID \
    APPLICATION_ADMIN_CLIENT_ID \
    APPLICATION_ADMIN_CLIENT_SECRET \
    POSTGRES_ADMIN_GROUP_OBJECT_ID \
    POSTGRES_ADMIN_GROUP_NAME \
    API_VERSION \
    AIRLOCK_PROCESSOR_VERSION \
    RESOURCE_PROCESSOR_VERSION

  log::h1 "OpenTofu Init"
  tofu::run_with_retry init -reconfigure

  TS=$(date +"%s")
  local PLAN_FILE="${TS}-opentre-core.tfplan"

  log::h1 "OpenTofu Plan"
  tofu::run_with_retry plan -out "$PLAN_FILE"

  log::h1 "OpenTofu Apply"
  tofu::run apply -auto-approve "$PLAN_FILE"

  rm --force "$PLAN_FILE"

  log::h1 "Done"
}

main
