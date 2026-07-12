#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# entra-create-automation-admin.sh
#
# Creates an Automation Admin service principal for TRE. This is optional and
# is used when you want to run the E2E tests locally or automatically
# register bundles in the TRE.
#
# Usage:
#   ./entra-create-automation-admin.sh [OPTIONS]
#
# Required:
#   --name                      Prefix for app registration names e.g. "TRE"
#
# Optional:
#   --reset-password            Reset the service principal password (true|false)
#   --help                      Show this help message
#
# Examples:
#   ./entra-create-automation-admin.sh --name TRE
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../libraries/bash.sh"
source "${SCRIPT_DIR}/../../libraries/entra.sh"

# ---------------------------------------------------------------------------
# Input parameters
# ---------------------------------------------------------------------------
APP_NAME=""
RESET_PASSWORD=false

# ---------------------------------------------------------------------------
# Computed state
# ---------------------------------------------------------------------------
appName=""
appId=""
spPassword=""
currentUserId=""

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

  print_outputs
}

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

usage() {
  awk '/^# -{3}/{n++; if(n==2){exit}; next} n==1{print}' "$0" | sed 's/^# \{0,2\}//'
  exit 0
}

log()  { echo "[INFO]  $*" >&2; }
warn() { echo "[WARN]  $*" >&2; }
die()  { echo "[ERROR] $*" >&2; exit 1; }

parse_args() {
  [[ $# -eq 0 ]] && usage

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --name)               APP_NAME=$2;         shift 2 ;;
      --reset-password)     RESET_PASSWORD=$2;    shift 2 ;;
      --help)                usage ;;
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
  appName="${APP_NAME} Automation Admin"

  currentUserId=$(az ad signed-in-user show --query 'id' --output tsv --only-show-errors)

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local tenant
  tenant=$(az rest -m get -u "${msGraphUri}/domains" -o json \
    | jq -r '.value[] | select(.isDefault == true) | .id')

  log "Tenant   : ${tenant}"
  log "App name : ${appName}"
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

  local msGraphUri
  msGraphUri="$(entra::get_msgraph_url)"

  local appDefinition
  appDefinition=$(
    export appName
    envsubst < "${SCRIPT_DIR}/app-definitions/automation-admin-app-definition.json"
  )

  if [[ -n "${appObjectId}" ]]; then
    log "\"${appName}\" already exists — Object ID: ${appObjectId}. Skipping creation."

    appId=$(az ad app show --id "${appObjectId}" --query "appId" --output tsv --only-show-errors)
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

  local spId
  spId=$(az ad sp list --filter "appId eq '${appId}'" --query '[0].id' --output tsv --only-show-errors)
  log "Service principal — Object ID: ${spId}"
}

# ---------------------------------------------------------------------------
# outputs
# ---------------------------------------------------------------------------

print_outputs() {
  log ""
  log "--- Complete ---"
  echo "AUTOMATION_ADMIN_CLIENT_ID=\"${appId}\""
  echo "AUTOMATION_ADMIN_CLIENT_SECRET=\"${spPassword}\""
}

main "$@"
