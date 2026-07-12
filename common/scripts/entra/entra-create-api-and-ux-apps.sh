#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# entra-create-api-and-ux-apps.sh
#
# Creates the API and UX app registrations required by Azure TRE, along with
# service principals and optional admin consent.
#
# Usage:
#   ./entra-create-api-and-ux-apps.sh [OPTIONS]
#
# Required:
#   --name                      Prefix for app registration names e.g. "TRE"
#
# Optional:
#   --tre-url                   TRE URL, used to build auth redirect URLs
#   --admin-consent             Grant admin consent (requires directory admin)
#   --reset-password            Reset the service principal password (true|false)
#   --custom-domain             Custom domain for additional redirect URLs
#   --automation-clientid       App ID of an automation admin (see
#                                entra-create-automation-admin.sh) to grant TREAdmin
#                                access to the API app, for client-credentials login
#   --help                      Show this help message
#
# Examples:
#   ./entra-create-api-and-ux-apps.sh --name TRE \
#      --tre-url https://mytre.region.cloudapp.azure.com --admin-consent \
#      --automation-clientid "$AUTOMATION_ADMIN_CLIENT_ID"
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../libraries/az.sh"
source "${SCRIPT_DIR}/../../libraries/bash.sh"
source "${SCRIPT_DIR}/../../libraries/entra.sh"

# ---------------------------------------------------------------------------
# Input parameters
# ---------------------------------------------------------------------------
APP_NAME=""
TRE_URL=""
RESET_PASSWORD=false
GRANT_ADMIN_CONSENT=0
CUSTOM_DOMAIN=""
AUTOMATION_CLIENT_ID=""

# ---------------------------------------------------------------------------
# Computed state
# ---------------------------------------------------------------------------
appName=""
uxAppName=""
appId=""
uxAppId=""
spId=""
uxSpId=""
spPassword=""
currentUserId=""
msGraphSp=""
msGraphObjectId=""
userImpersonationScopeId=""
adminRoleId=""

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

  create_api_app
  create_api_service_principal
  grant_api_permissions
  grant_automation_admin_access

  create_ux_app
  create_ux_service_principal
  grant_ux_permissions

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
      --name)                     APP_NAME=$2;            shift 2 ;;
      --admin-consent)            GRANT_ADMIN_CONSENT=1;  shift 1 ;;
      --tre-url)                  TRE_URL=$2;             shift 2 ;;
      --reset-password)           RESET_PASSWORD=$2;      shift 2 ;;
      --custom-domain)            CUSTOM_DOMAIN=$2;       shift 2 ;;
      --automation-clientid)      AUTOMATION_CLIENT_ID=$2; shift 2 ;;
      --help)                     usage ;;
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
  appName="${APP_NAME} API"
  uxAppName="${APP_NAME} UX"

  currentUserId=$(az ad signed-in-user show --query 'id' --output tsv --only-show-errors)

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local tenant
  tenant=$(az rest -m get -u "${msGraphUri}/domains" -o json \
    | jq -r '.value[] | select(.isDefault == true) | .id')
  log "Tenant       : ${tenant}"
  log "API app name : ${appName}"
  log "UX app name  : ${uxAppName}"
  [[ -n "${TRE_URL}" ]]          && log "TRE URL      : ${TRE_URL}"
  log "Admin consent: $([[ "${GRANT_ADMIN_CONSENT}" -eq 1 ]] && echo yes || echo no)"

  log "Fetching Microsoft Graph service principal..."
  msGraphSp=$(entra::get_msgraph_sp)
  msGraphObjectId=$(echo "${msGraphSp}" | jq -r '.id')
}

# ---------------------------------------------------------------------------
# API app
# ---------------------------------------------------------------------------

create_api_app() {
  log ""
  log "--- API App Registration ---"

  local userRoleId
  userRoleId=$(bash::get_uuid)
  adminRoleId=$(bash::get_uuid)
  userImpersonationScopeId=$(bash::get_uuid)
  local appObjectId=""

  local existingApp
  existingApp=$(entra::get_existing_app_by_name "${appName}")
  if [[ -n "${existingApp}" ]]; then
    appObjectId=$(echo "${existingApp}"           | jq -r '.id')
    userRoleId=$(echo "${existingApp}"            | jq -r '.appRoles[] | select(.value == "TREUser").id')
    adminRoleId=$(echo "${existingApp}"           | jq -r '.appRoles[] | select(.value == "TREAdmin").id')
    userImpersonationScopeId=$(echo "${existingApp}" | jq -r '.api.oauth2PermissionScopes[] | select(.value == "user_impersonation").id')
    [[ -z "${userRoleId}" ]]               && userRoleId=$(bash::get_uuid)
    [[ -z "${adminRoleId}" ]]              && adminRoleId=$(bash::get_uuid)
    [[ -z "${userImpersonationScopeId}" ]] && userImpersonationScopeId=$(bash::get_uuid)
  fi

  local roleUserReadAll
  local roleDirectoryReadAll
  local scope_email
  local scope_profile
  local scope_openid
  local msGraphAppId

  roleUserReadAll=$(entra::get_msgraph_role_id_from_sp "${msGraphSp}" "User.Read.All")
  roleDirectoryReadAll=$(entra::get_msgraph_role_id_from_sp "${msGraphSp}" "Directory.Read.All")
  scope_email=$(entra::get_msgraph_scope_id_from_sp "${msGraphSp}" "email")
  scope_profile=$(entra::get_msgraph_scope_id_from_sp "${msGraphSp}" "profile")
  scope_openid=$(entra::get_msgraph_scope_id_from_sp "${msGraphSp}" "openid")
  msGraphAppId=$(entra::get_msgraph_appid)


  local appDefinition
  appDefinition=$(
    export appName \
         userImpersonationScopeId \
         userRoleId \
         adminRoleId \
         msGraphAppId \
         roleUserReadAll \
         roleDirectoryReadAll \
         scope_email \
         scope_openid \
         scope_profile
    envsubst < "${SCRIPT_DIR}/app-definitions/api-app-definition.json" | jq -c .
  )

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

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
    az ad app update --id "${appId}" --identifier-uris "api://${appId}" --only-show-errors
    log "\"${appName}\" created — App ID: ${appId}"
  fi

  az ad app owner add --id "${appId}" --owner-object-id "${currentUserId}" --only-show-errors
}

create_api_service_principal() {
  log ""
  log "--- API Service Principal ---"

  spPassword=$(entra::create_or_update_service_principal "${appId}" "${RESET_PASSWORD}")
  spId=$(az ad sp list --filter "appId eq '${appId}'" --query '[0].id' --output tsv --only-show-errors)
  log "Service principal — Object ID: ${spId}"
}

grant_api_permissions() {
  log ""
  log "--- API Permissions ---"

  log "Granting delegated scopes: email openid profile"
  az ad app permission grant --id "${spId}" --api "${msGraphObjectId}" \
    --scope "email openid profile" --output none --only-show-errors

  if [[ "${GRANT_ADMIN_CONSENT}" -eq 1 ]]; then
    log "Granting admin consent for \"${appName}\"..."
    local directoryReadAllId userReadAllId
    directoryReadAllId=$(entra::get_msgraph_role_id_from_sp "${msGraphSp}" "Directory.Read.All")
    userReadAllId=$(entra::get_msgraph_role_id_from_sp "${msGraphSp}" "User.Read.All")
    entra::grant_admin_consent "${spId}" "${msGraphObjectId}" "${directoryReadAllId}"
    entra::grant_admin_consent "${spId}" "${msGraphObjectId}" "${userReadAllId}"
    log "Admin consent granted."
  fi
}

grant_automation_admin_access() {
  [[ -z "${AUTOMATION_CLIENT_ID}" ]] && return 0

  log ""
  log "--- Automation Admin Access ---"

  local existingAutomationApp
  existingAutomationApp=$(entra::get_existing_app_by_id "${AUTOMATION_CLIENT_ID}")
  [[ -z "${existingAutomationApp}" ]] && die "No app registration found with App ID '${AUTOMATION_CLIENT_ID}'"

  local automationAppObjectId
  local automationAppName
  automationAppObjectId=$(echo "${existingAutomationApp}" | jq -r '.id')
  automationAppName=$(echo "${existingAutomationApp}" | jq -r '.displayName')
  log "Found \"${automationAppName}\" — Object ID: ${automationAppObjectId}"

  local automationApiAccess
  automationApiAccess=$(
    export appId userImpersonationScopeId adminRoleId
    envsubst < "${SCRIPT_DIR}/app-definitions/automation-admin-resource-access.json" | jq -c .
  )

  log "Granting \"${automationAppName}\" access to \"${appName}\" (user_impersonation, TREAdmin)..."
  entra::update_resource_access "${automationAppObjectId}" "${appId}" "${automationApiAccess}"

  if [[ "${GRANT_ADMIN_CONSENT}" -eq 1 ]]; then
    log "Granting admin consent for \"${automationAppName}\"..."
    local automationSpId
    automationSpId=$(az ad sp list --filter "appId eq '${AUTOMATION_CLIENT_ID}'" --query '[0].id' --output tsv --only-show-errors)
    [[ -z "${automationSpId}" ]] && die "No service principal found for App ID '${AUTOMATION_CLIENT_ID}'"

    entra::grant_admin_consent "${automationSpId}" "${spId}" "${adminRoleId}"
    az ad app permission grant --id "${automationSpId}" --api "${appId}" \
      --scope "user_impersonation" --output none --only-show-errors
    log "Admin consent granted."
  fi
}

# ---------------------------------------------------------------------------
# UX app
# ---------------------------------------------------------------------------

create_ux_app() {
  log ""
  log "--- UX App Registration ---"

  local redirectUris
  redirectUris=$(jq -cn '["http://localhost:8000/api/docs/oauth2-redirect","http://localhost:3000"]')

  if [[ -n "${TRE_URL}" ]]; then
    redirectUris=$(jq -cn --arg url "${TRE_URL}" --argjson uris "${redirectUris}" \
      '$uris + [$url, ($url + "/api/docs/oauth2-redirect")]')
  fi

  if [[ -n "${CUSTOM_DOMAIN}" ]]; then
    local customDomainUrl="https://${CUSTOM_DOMAIN}"
    redirectUris=$(jq -cn --arg url "${customDomainUrl}" --argjson uris "${redirectUris}" \
      '$uris + [$url, ($url + "/api/docs/oauth2-redirect")]')
  fi
  log "Redirect URIs: $(echo "${redirectUris}" | jq -r '.[]' | tr '\n' ' ')"

  local scope_email
  local scope_offline_access
  local msGraphAppId

  scope_email=$(entra::get_msgraph_scope_id_from_sp "${msGraphSp}" "email")
  scope_offline_access=$(entra::get_msgraph_scope_id_from_sp "${msGraphSp}" "offline_access")
  msGraphAppId=$(entra::get_msgraph_appid)

  local uxAppDefinition

  uxAppDefinition=$(
    export uxAppName \
           msGraphAppId \
           scope_email \
           scope_offline_access \
           appId \
           userImpersonationScopeId
    envsubst < "${SCRIPT_DIR}/app-definitions/ux-app-definition.json" \
    | jq -c --argjson redirectUris "${redirectUris}" '.spa.redirectUris = $redirectUris'
  )

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local existingUXApp
  existingUXApp=$(entra::get_existing_app_by_name "${uxAppName}")

  if [[ -n "${existingUXApp}" ]]; then
    local uxObjectId
    uxObjectId=$(echo "${existingUXApp}" | jq -r '.id')
    log "Updating \"${uxAppName}\" — Object ID: ${uxObjectId}"
    az rest --method PATCH --uri "${msGraphUri}/applications/${uxObjectId}" \
      --headers Content-Type=application/json --body "${uxAppDefinition}"
    uxAppId=$(az ad app show --id "${uxObjectId}" --query "appId" --output tsv --only-show-errors)
    log "\"${uxAppName}\" updated — App ID: ${uxAppId}"
  else
    log "Creating \"${uxAppName}\"..."
    uxAppId=$(az rest --method POST --uri "${msGraphUri}/applications" \
      --headers Content-Type=application/json --body "${uxAppDefinition}" \
      --output tsv --query "appId")
    entra::wait_for_new_app_registration "${uxAppId}"
    log "\"${uxAppName}\" created — App ID: ${uxAppId}"
  fi

  az ad app owner add --id "${uxAppId}" --owner-object-id "${currentUserId}" --only-show-errors
}

create_ux_service_principal() {
  log ""
  log "--- UX Service Principal ---"

  uxSpId=$(az ad sp list --filter "appId eq '${uxAppId}'" --query '[0].id' --output tsv --only-show-errors)
  if [[ -z "${uxSpId}" ]]; then
    log "Creating service principal for \"${uxAppName}\"..."
    uxSpId=$(az ad sp create --id "${uxAppId}" --query 'id' --output tsv --only-show-errors)
    entra::wait_for_new_service_principal "${uxSpId}"
    log "Service principal created — Object ID: ${uxSpId}"
  else
    log "Service principal already exists — Object ID: ${uxSpId}"
  fi

  az ad app owner add --id "${uxAppId}" --owner-object-id "${uxSpId}" --only-show-errors
}

grant_ux_permissions() {
  log ""
  log "--- UX Permissions ---"

  log "Granting delegated scopes: offline_access openid"
  az ad app permission grant --id "${uxSpId}" --api "${msGraphObjectId}" \
    --scope "offline_access openid" --output none --only-show-errors

  log "Granting delegated scope: user_impersonation on API app"
  az ad app permission grant --id "${uxSpId}" --api "${appId}" \
    --scope "user_impersonation" --output none --only-show-errors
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
  echo "API_CLIENT_ID=\"${appId}\""
  echo "API_CLIENT_SECRET=\"${spPassword}\""
  echo "UI_CLIENT_ID=\"${uxAppId}\""
}

main "$@"
