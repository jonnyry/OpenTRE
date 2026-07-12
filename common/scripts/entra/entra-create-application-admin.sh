#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# entra-create-application-admin.sh
#
# Creates an Application Administrator service principal for TRE.
# This identity is used to manage AAD Application creation within TRE, and
# the permission level is determined by AUTO_WORKSPACE_APP_REGISTRATION.
#
# Usage:
#   ./entra-create-application-admin.sh [OPTIONS]
#
# Required:
#   --name                      Prefix for app registration names e.g. "TRE"
#
# Optional:
#   --admin-consent                     Grant admin consent (requires directory admin)
#   --reset-password                    Reset the service principal password (true|false)
#   --auto-workspace-group-creation     Grant Group.Create permission (true|false)
#   --auto-grant-workspace-consent      Grant DelegatedPermissionGrant.ReadWrite.All (true|false)
#   --help                              Show this help message
#
# Examples:
#   ./entra-create-application-admin.sh --name TRE --admin-consent
#   ./entra-create-application-admin.sh --name TRE --admin-consent \
#                                       --auto-workspace-group-creation true
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../libraries/bash.sh"
source "${SCRIPT_DIR}/../../libraries/entra.sh"

# ---------------------------------------------------------------------------
# Input parameters
# ---------------------------------------------------------------------------
APP_NAME=""
GRANT_ADMIN_CONSENT=0
RESET_PASSWORD=false
AUTO_WORKSPACE_GROUP_CREATION=false
AUTO_GRANT_WORKSPACE_CONSENT=false

# ---------------------------------------------------------------------------
# Computed state
# ---------------------------------------------------------------------------
appName=""
appId=""
spId=""
spPassword=""
currentUserId=""
msGraphObjectId=""
applicationPermissionIds=()
roleApplicationPermissions=()
roleApplicationPermissionsJson=""

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

main() {
  bash::require_cmd az
  bash::require_cmd jq

  parse_args "$@"
  validate_args

  log "Checking Azure CLI login status..."
  az account show --output none --only-show-errors \
    || die "Not logged in. Run: az login -t <tenant> --allow-no-subscriptions"

  init_context

  create_app
  create_service_principal
  grant_permissions

  print_outputs
}

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

usage() {
  awk '/^# -{3}/{n++; if(n==2){exit}; next} n==1{print}' "$0" | sed 's/^# \{0,2\}//'
  exit 0
}

log()         { echo "[INFO]  $*" >&2; }
warn()        { echo "[WARN]  $*" >&2; }
die()         { echo "[ERROR] $*" >&2; exit 1; }

parse_args() {
  [[ $# -eq 0 ]] && usage

  while [[ $# -gt 0 ]]; do
  case "$1" in
    --name)                             APP_NAME=$2;                        shift 2 ;;
    --admin-consent)                    GRANT_ADMIN_CONSENT=1;              shift 1 ;;
    --reset-password)                   RESET_PASSWORD=$2;                  shift 2 ;;
    --auto-workspace-group-creation)    AUTO_WORKSPACE_GROUP_CREATION=$2;   shift 2 ;;
    --auto-grant-workspace-consent)     AUTO_GRANT_WORKSPACE_CONSENT=$2;    shift 2 ;;
    --help)                         usage ;;
    *) die "Unknown argument: $1. Run with --help for usage." ;;
  esac
  done
}

validate_args() {
  [[ -n "${APP_NAME}" ]] || die "--name is required"
  [[ "${RESET_PASSWORD}" == "true" || "${RESET_PASSWORD}" == "false" ]] \
    || die "--reset-password must be 'true' or 'false'"
}

# ---------------------------------------------------------------------------
# context
# ---------------------------------------------------------------------------

init_context() {
  appName="${APP_NAME} Application Admin"

  currentUserId=$(az ad signed-in-user show --query 'id' --output tsv --only-show-errors)

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local tenant
  tenant=$(az rest -m get -u "${msGraphUri}/domains" -o json \
    | jq -r '.value[] | select(.isDefault == true) | .id')
  local permissions=("Application.ReadWrite.OwnedBy" "Application.ReadWrite.All" "Directory.Read.All")
  [[ "${AUTO_WORKSPACE_GROUP_CREATION}" == "true" ]] && permissions+=("Group.Create")
  [[ "${AUTO_GRANT_WORKSPACE_CONSENT}" == "true" ]]  && permissions+=("DelegatedPermissionGrant.ReadWrite.All")

  log "Tenant       : ${tenant}"
  log "App name     : ${appName}"
  log "Permissions  : ${permissions[*]}"
  log "Admin consent: $([[ "${GRANT_ADMIN_CONSENT}" -eq 1 ]] && echo yes || echo no)"

  log "Fetching Microsoft Graph service principal..."
  local msGraphSp
  msGraphSp=$(entra::get_msgraph_sp)
  msGraphObjectId=$(echo "${msGraphSp}" | jq -r '.id')

  log "Resolving application permission IDs..."
  local permission
  for permission in "${permissions[@]}"; do
    local permId
    permId=$(entra::get_msgraph_role_id_from_sp "${msGraphSp}" "${permission}")
    applicationPermissionIds+=("${permId}")
    roleApplicationPermissions+=("$(jq -cn --arg id "${permId}" '{"id": $id, "type": "Role"}')")
  done
  roleApplicationPermissionsJson=$(printf '%s\n' "${roleApplicationPermissions[@]}" | jq -sc '.')
}

# ---------------------------------------------------------------------------
# App registration
# ---------------------------------------------------------------------------

create_app() {
  log ""
  log "--- App Registration ---"

  local appObjectId=""
  local existingApp
  existingApp=$(entra::get_existing_app_by_name "${appName}")

  if [[ -n "${existingApp}" ]]; then
    appObjectId=$(echo "${existingApp}" | jq -r '.id')
  fi

  local msGraphAppId
  msGraphAppId=$(entra::get_msgraph_appid)

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local appDefinition
  appDefinition=$(
    export appName \
         msGraphAppId
    envsubst < "${SCRIPT_DIR}/app-definitions/app-admin-app-definition.json" \
    | jq -c --argjson access "${roleApplicationPermissionsJson}" \
      '.requiredResourceAccess[0].resourceAccess = $access'
  )

  if [[ -n "${appObjectId}" ]]; then
    log "Updating \"${appName}\" — Object ID: ${appObjectId}"

    az rest --method PATCH --uri "${msGraphUri}/applications/${appObjectId}" \
      --headers Content-Type=application/json --body "${appDefinition}"

    appId=$(az ad app show --id "${appObjectId}" --query "appId" --output tsv --only-show-errors)

    log "\"${appName}\" updated — App ID: ${appId}"
  else
    log "Creating \"${appName}\"..."

    appId=$(az rest --method POST --uri "${msGraphUri}/applications" \
      --headers Content-Type=application/json --body "${appDefinition}" \
      --output tsv --query "appId")

    entra::wait_for_new_app_registration "${appId}"

    log "\"${appName}\" created — App ID: ${appId}"
  fi

  az ad app owner add --id "${appId}" --owner-object-id "${currentUserId}" --only-show-errors
}

create_service_principal() {
  log ""
  log "--- Service Principal ---"

  spPassword=$(entra::create_or_update_service_principal "${appId}" "${RESET_PASSWORD}")
  spId=$(az ad sp list --filter "appId eq '${appId}'" --query '[0].id' --output tsv --only-show-errors)
  log "Service principal — Object ID: ${spId}"
}

grant_permissions() {
  log ""
  log "--- Permissions ---"

  if [[ "${GRANT_ADMIN_CONSENT}" -eq 1 ]]; then
    log "Granting admin consent for \"${appName}\"..."
    entra::wait_for_new_service_principal "${spId}"
    local permissionId
    for permissionId in "${applicationPermissionIds[@]}"; do
      entra::grant_admin_consent "${spId}" "${msGraphObjectId}" "${permissionId}"
    done
    log "Admin consent granted."
  fi
}

# ---------------------------------------------------------------------------
# outputs
# ---------------------------------------------------------------------------

print_outputs() {
  if [[ "${GRANT_ADMIN_CONSENT}" -eq 0 ]]; then
    warn "Admin consent has not been granted. Either:"
    warn "  - Re-run with --admin-consent, or"
    warn "  - Grant consent manually in the Azure Portal under App Registrations."
  fi

  log ""
  log "--- Complete ---"
  echo "APPLICATION_ADMIN_CLIENT_ID=\"${appId}\""
  echo "APPLICATION_ADMIN_CLIENT_SECRET=\"${spPassword}\""
}

main "$@"
