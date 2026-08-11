#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# delete-opentre.sh
#
# Deletes the OpenTRE environment (management + core resource groups).
# Handles locks, diagnostic settings, key vaults, log analytics linked storage,
# and ACR repositories before deleting resource groups, so re-deployment on
# the same name is possible.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/az-acr-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/az-kv-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"

AUTO_CONFIRM="false"

function main() {
  parse_args "$@"

  log::banner "delete-opentre.sh"

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "AZURE_SUBSCRIPTION_ID" \
    "OPENTREID" \
    "MGMT_RESOURCE_GROUP_NAME" \
    "CORE_RESOURCE_GROUP_NAME"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  WORKSPACE_RG_NAMES=$(find_workspace_resource_groups "${CORE_RESOURCE_GROUP_NAME}")

  log::h1 "Confirm deletion of ${OPENTREID} environment"
  confirm "$AUTO_CONFIRM" "$MGMT_RESOURCE_GROUP_NAME" "$CORE_RESOURCE_GROUP_NAME" "$WORKSPACE_RG_NAMES"

  for WORKSPACE_RG_NAME in $WORKSPACE_RG_NAMES; do
    process_resource_group "$WORKSPACE_RG_NAME"
  done

  process_resource_group "$MGMT_RESOURCE_GROUP_NAME"
  process_resource_group "$CORE_RESOURCE_GROUP_NAME"

  log::h1 "Done"
}

function parse_args() {
  while [[ $# -gt 0 ]]; do
    case "${1:-}" in
      --confirm-destroy)
        AUTO_CONFIRM="true"
        shift
        ;;
      *)
        echo "Unknown argument: $1" >&2
        exit 1
        ;;
    esac
  done
}

function process_resource_group() {
  local RG="${1:?RG not set}"

  log::h1 "=== Processing resource group: ${RG} ==="

  if ! az::run group show --name "${RG}" > /dev/null 2>&1; then
    echo "Resource group ${RG} not found, skipping."
    return
  fi

  log::h2 "Deleting locks from ${RG}"
  delete_locks "${RG}"

  log::h2 "Deleting diagnostics from ${RG}"
  delete_diagnostics "${RG}"

  log::h2 "Deleting key vaults from ${RG}"
  delete_key_vaults "${RG}"

  log::h2 "Deleting log analytics storage from ${RG}"
  delete_log_analytics_linked_storage "${RG}"

  log::h2 "Removing private link scope associations from ${RG}"
  delete_private_link_scope_associations "${RG}"

  log::h2 "Deleting log analytics workspaces from ${RG}"
  delete_log_analytics_workspaces "${RG}"

  log::h2 "Deleting recovery service vaults from ${RG}"
  delete_recovery_service_vaults "${RG}"

  log::h2 "Deleting container registries from ${RG}"
  purge_container_repositories "${RG}"

  log::h2 "Unassign subscription level role assignments for user managed identities in ${RG}"
  unassign_subscription_role_assignments "${RG}"

  log::h2 "Deleting resource group ${RG}"
  delete_resource_group "${RG}"
}

function confirm() {
  local AUTO_CONFIRM="${1:?AUTO_CONFIRM not set}"
  local MGMT_RG_NAME="${2:?MGMT_RG_NAME not set}"
  local CORE_RG_NAME="${3:?CORE_RG_NAME not set}"
  local WORKSPACE_RG_NAMES="${4:-}"

  echo ""
  log::red "This will delete the following resource groups and all their contents:"
  log::red "  - ${MGMT_RG_NAME}"
  log::red "  - ${CORE_RG_NAME}"

  if [[ -n "${WORKSPACE_RG_NAMES}" ]]; then
    log::red "  - ${WORKSPACE_RG_NAMES//$'\n'/$'\n'"  - "}"
  fi

  if [[ "${AUTO_CONFIRM}" == "true" ]]; then
    echo -e "\nContinuing without confirmation due to --confirm-destroy flag."
    return
  fi

  echo ""
  read -r -p "Are you sure you want to continue? (y/N) " REPLY
  echo ""
  if [[ ! "${REPLY}" =~ ^[Yy]$ ]]; then
    echo "Aborted."
    exit 0
  fi
}

function find_workspace_resource_groups() {
  local CORE_RG_NAME="${1:?CORE_RG_NAME not set}"

  az::run --quiet group list --query "[?starts_with(name, '${CORE_RG_NAME}-ws-')].[name]" --output tsv | sort -r
}

function delete_locks() {
  local RG_NAME="${1:?RG_NAME not set}"
  local LOCKS

  LOCKS=$(az::run lock list --resource-group "${RG_NAME}" --query "[].id" --output tsv | tr -d \')

  for LOCK in $LOCKS; do
    echo "Deleting lock ${LOCK}..."
    az::run lock delete --ids "${LOCK}"
  done
}

function delete_diagnostics() {
  local RG_NAME="${1:?RG_NAME not set}"
  local RESOURCE_IDS

  RESOURCE_IDS=$(az::run resource list --resource-group "${RG_NAME}" --query '[].[id]' --output tsv)

  export -f delete_resource_diagnostics
  printf '%s\n' "$RESOURCE_IDS" | xargs -P 10 -I {} bash -c 'delete_resource_diagnostics "$@"' _ {}
}

function delete_resource_diagnostics() {
  local RESOURCE_ID="${1:?RESOURCE_ID not set}"
  local DIAG_NAMES

  echo "  Looking for diagnostic settings on ${RESOURCE_ID##*/}"
  DIAG_NAMES=$(az monitor diagnostic-settings list --resource "${RESOURCE_ID}" \
    --query "[].name" --output tsv 2>/dev/null || true)

  for DIAG_NAME in $DIAG_NAMES; do
    echo "Deleting diagnostic setting ${DIAG_NAME} on ${RESOURCE_ID}"
    az monitor diagnostic-settings delete --resource "${RESOURCE_ID}" --name "${DIAG_NAME}"
  done
}

function delete_key_vaults() {
  local RG_NAME="${1:?RG_NAME not set}"
  local KEY_VAULTS

  KEY_VAULTS=$(az::run keyvault list --resource-group "${RG_NAME}" --query "[].name" --output tsv)

  for KEY_VAULT in $KEY_VAULTS; do
    kv::add_network_exception "$KEY_VAULT"

    delete_key_vault_contents "${KEY_VAULT}" "${RG_NAME}"

    local PURGE_PROTECTION
    PURGE_PROTECTION=$(az::run keyvault show --name "${KEY_VAULT}" --resource-group "${RG_NAME}" --query "properties.enablePurgeProtection" -o tsv)

    echo "Deleting keyvault: ${KEY_VAULT}"
    az::run keyvault delete --name "${KEY_VAULT}" --resource-group "${RG_NAME}" --only-show-errors

    if [[ "${PURGE_PROTECTION}" != "true" ]]; then
      echo "Purging keyvault: ${KEY_VAULT}"
      az::run keyvault purge --name "${KEY_VAULT}"
    fi
  done
}

function delete_key_vault_contents() {
  local KEY_VAULT="${1:?KEY_VAULT not set}"
  local RG_NAME="${2:?RG_NAME not set}"

  echo "Deleting key vault contents..."

  local SECRETS KEYS CERTIFICATES ACCESS_POLICIES

  SECRETS=$(az::run keyvault secret list --vault-name "${KEY_VAULT}" --query '[].id' --output tsv)
  for SECRET_ID in $SECRETS; do
    echo "Deleting secret ${SECRET_ID}"
    az::run keyvault secret delete --id "${SECRET_ID}" --output none --only-show-errors
  done

  KEYS=$(az::run keyvault key list --vault-name "${KEY_VAULT}" --query '[].id' --output tsv)
  for KEY_ID in $KEYS; do
    echo "Deleting key ${KEY_ID}"
    az::run keyvault key delete --id "${KEY_ID}" --output none --only-show-errors
  done

  CERTIFICATES=$(az::run keyvault certificate list --vault-name "${KEY_VAULT}" --query '[].id' --output tsv)
  for CERTIFICATE_ID in $CERTIFICATES; do
    echo "Deleting certificate ${CERTIFICATE_ID}"
    az::run keyvault certificate delete --id "${CERTIFICATE_ID}" --output none --only-show-errors
  done

  ACCESS_POLICIES=$(az::run keyvault show --name "${KEY_VAULT}" --resource-group "${RG_NAME}" --query "properties.accessPolicies[].objectId" --output tsv)
  for POLICY_ID in $ACCESS_POLICIES; do
    echo "Deleting access policy ${POLICY_ID} from ${KEY_VAULT}"
    az::run keyvault delete-policy --name "${KEY_VAULT}" --resource-group "${RG_NAME}" --object-id "${POLICY_ID}"
  done
}

function delete_log_analytics_linked_storage() {
  local RG_NAME="${1:?RG_NAME not set}"
  local WORKSPACE_NAMES

  WORKSPACE_NAMES=$(az::run monitor log-analytics workspace list --resource-group "${RG_NAME}" --query '[].name' --output tsv)

  for WORKSPACE_NAME in $WORKSPACE_NAMES; do
    echo "Deleting linked storage for log analytics workspace ${WORKSPACE_NAME}..."
    local LINKED_STORAGE_IDS
    LINKED_STORAGE_IDS=$(az::run monitor log-analytics workspace linked-storage list \
      -g "${RG_NAME}" --workspace-name "${WORKSPACE_NAME}" --query '[].id' -o tsv 2>/dev/null)

    for LINKED_STORAGE_ID in $LINKED_STORAGE_IDS; do
      az rest --method delete --uri "${LINKED_STORAGE_ID}?api-version=2020-08-01"
    done
  done
}

function delete_private_link_scope_associations() {
  local RG_NAME="${1:?RG_NAME not set}"
  local SCOPE_NAMES

  SCOPE_NAMES=$(az::run monitor private-link-scope list --resource-group "${RG_NAME}" --query '[].name' --only-show-errors --output tsv)

  for SCOPE_NAME in $SCOPE_NAMES; do
    echo "Removing scoped resources from private link scope ${SCOPE_NAME}..."
    local SCOPED_RESOURCE_NAMES
    SCOPED_RESOURCE_NAMES=$(az::run monitor private-link-scope scoped-resource list \
      --resource-group "${RG_NAME}" --scope-name "${SCOPE_NAME}" --query '[].name' --only-show-errors --output tsv)

    for SCOPED_RESOURCE_NAME in $SCOPED_RESOURCE_NAMES; do
      echo "  Deleting scoped resource ${SCOPED_RESOURCE_NAME}..."
      az::run monitor private-link-scope scoped-resource delete \
        --resource-group "${RG_NAME}" --scope-name "${SCOPE_NAME}" --name "${SCOPED_RESOURCE_NAME}" --only-show-errors --yes
    done
  done
}

function delete_log_analytics_workspaces() {
  local RG_NAME="${1:?RG_NAME not set}"
  local WORKSPACE_NAMES

  WORKSPACE_NAMES=$(az::run monitor log-analytics workspace list --resource-group "${RG_NAME}" --query '[].name' --output tsv)

  for WORKSPACE_NAME in $WORKSPACE_NAMES; do
    echo "Deleting log analytics workspace ${WORKSPACE_NAME}..."
    az::run monitor log-analytics workspace delete --resource-group "${RG_NAME}" --workspace-name "${WORKSPACE_NAME}" --yes --force
  done
}

function delete_recovery_service_vaults() {
  local RG_NAME="${1:?RG_NAME not set}"
  local VAULT_NAMES

  VAULT_NAMES=$(az::run backup vault list --resource-group "${RG_NAME}" --query '[].name' --output tsv)

  for VAULT_NAME in $VAULT_NAMES; do

    local BACKUP_CONTAINERS
    BACKUP_CONTAINERS=$(az::run backup container list --resource-group "${RG_NAME}" --vault-name "${VAULT_NAME}" \
      --backup-management-type AzureStorage --query "[?properties.registrationStatus != 'SoftDeleted'].name" --output tsv)

    for BACKUP_CONTAINER in $BACKUP_CONTAINERS; do

      echo "  Removing backup items from container ${BACKUP_CONTAINER} from recovery service vault ${VAULT_NAME}..."

      local BACKUP_ITEMS
      BACKUP_ITEMS=$(az::run backup item list --resource-group "${RG_NAME}" --vault-name "${VAULT_NAME}" \
        --container-name "${BACKUP_CONTAINER}" --query '[].name' --output tsv)

      for BACKUP_ITEM in $BACKUP_ITEMS; do
        echo "    Disabling backup protection on item ${BACKUP_ITEM} from recovery service vault ${VAULT_NAME}..."
        az::run backup protection disable --resource-group "${RG_NAME}" --vault-name "${VAULT_NAME}" --container-name "${BACKUP_CONTAINER}" \
          --item-name "${BACKUP_ITEM}" --delete-backup-data "true" --output none --yes
      done

      echo "  Unregistering backup container ${BACKUP_CONTAINER} from recovery service vault ${VAULT_NAME}..."
      local UNREGISTER_STDERR
      UNREGISTER_STDERR=$(mktemp)

      az::run backup container unregister --resource-group "${RG_NAME}" --vault-name "${VAULT_NAME}" \
        --container-name "${BACKUP_CONTAINER}" --yes 2>"${UNREGISTER_STDERR}" || true

      local UNREGISTER_OUTPUT
      UNREGISTER_OUTPUT=$(cat "${UNREGISTER_STDERR}")
      rm -f "${UNREGISTER_STDERR}"
      echo "${UNREGISTER_OUTPUT}"

      if echo "${UNREGISTER_OUTPUT}" | grep -q "BMSContainerStatusNotRegistered"; then
        echo "  Container ${BACKUP_CONTAINER} already unregistered, skipping."
      elif echo "${UNREGISTER_OUTPUT}" | grep -q "CloudInternalError"; then
        echo "  Container ${BACKUP_CONTAINER} unregistered (CloudInternalError is a known false positive)."
      elif [ -n "${UNREGISTER_OUTPUT}" ]; then
        echo "  ERROR: Unexpected error unregistering container ${BACKUP_CONTAINER}: ${UNREGISTER_OUTPUT}" >&2
        return 1
      fi

    done

    echo "Deleting recovery service vault ${VAULT_NAME}..."
    az::run backup vault delete --resource-group "${RG_NAME}" --name "${VAULT_NAME}" --yes
  done
}

function purge_container_repositories() {
  local RG_NAME="${1:?RG_NAME not set}"
  local ACRS

  ACRS=$(az::run acr list --resource-group "${RG_NAME}" --query '[].name' --output tsv)

  for ACR in $ACRS; do
    echo "Found container registry ${ACR}, deleting repositories..."

    acr::add_network_exception "$ACR"

    local REPOSITORIES
    REPOSITORIES=$(az::run acr repository list --name "${ACR}" --output tsv)

    for REPOSITORY in $REPOSITORIES; do
      echo "  Deleting: ${REPOSITORY}"
      az::run acr repository delete --name "${ACR}" --repository "${REPOSITORY}" --yes --output none
    done
  done
}

function unassign_subscription_role_assignments() {
  local RG_NAME="${1:?RG_NAME not set}"

  UMIS=$(az::run identity list --resource-group "${RG_NAME}" --query "[].name" --output tsv)

  for UMI in $UMIS; do
    echo "Finding subscription level role assignments for user managed identity ${UMI}..."

    local PRINCIPAL_ID
    PRINCIPAL_ID=$(az::run identity show --resource-group "${RG_NAME}" --name "${UMI}" --query "principalId" --output tsv)

    local ROLES
    ROLES=$(az::run role assignment list --assignee-object-id "${PRINCIPAL_ID}" --scope "/subscriptions/${AZURE_SUBSCRIPTION_ID}" --fill-principal-name false --query "[].roleDefinitionName" --output tsv)

    while IFS= read -r ROLE; do
      [[ -z "$ROLE" ]] && continue
      echo "  Deleting role assignment ${ROLE}..."
      az::run role assignment delete --assignee-object-id "${PRINCIPAL_ID}" --scope "/subscriptions/${AZURE_SUBSCRIPTION_ID}" --role "${ROLE}"
    done <<< "$ROLES"
  done
}

function delete_resource_group() {
  local RG_NAME="${1:?RG_NAME not set}"

  az::run group delete --resource-group "${RG_NAME}" --yes
}

main "$@"
