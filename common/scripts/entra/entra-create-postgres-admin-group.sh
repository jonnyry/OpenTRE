#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# entra-create-postgres-admin-group.sh
#
# Creates (idempotently) the Entra security group that is the PostgreSQL Entra
# admin, and adds members to it. The deploying principals authenticate through
# this group, so the Postgres admin is always principal_type "Group" — no need
# to detect whether a member is a User or a Service Principal.
#
# Always adds the current signed-in principal as a member. Optionally adds a
# service principal (by its app/client id), used for the GitHub CI identity.
#
# Usage:
#   ./entra-create-postgres-admin-group.sh [OPTIONS]
#
# Required:
#   --name                      Prefix for the group name (Open TRE ID)
#
# Optional:
#   --sp-app-id                 App (client) id of a service principal to also add
#   --help                      Show this help message
#
# Examples:
#   ./entra-create-postgres-admin-group.sh --name mytre
#   ./entra-create-postgres-admin-group.sh --name mytre --sp-app-id <gh-app-id>
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../libraries/bash.sh"

# ---------------------------------------------------------------------------
# Input parameters
# ---------------------------------------------------------------------------
APP_NAME=""
MEMBER_SP_APP_ID=""

# ---------------------------------------------------------------------------
# Computed state
# ---------------------------------------------------------------------------
groupName=""
groupObjectId=""

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

main() {
  bash::require_cmd az

  parse_args "$@"
  validate_args

  log "Checking Azure CLI login status..."
  az account show --output none --only-show-errors \
    || die "Not logged in. Run: az login"

  ensure_group
  add_current_principal
  add_sp_member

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
      --name)       APP_NAME=$2;          shift 2 ;;
      --sp-app-id)  MEMBER_SP_APP_ID=$2;  shift 2 ;;
      --help)       usage ;;
      *) die "Unknown argument: $1. Run with --help for usage." ;;
    esac
  done
}

validate_args() {
  [[ -n "${APP_NAME}" ]] || die "--name is required"
}

# ---------------------------------------------------------------------------
# group + membership
# ---------------------------------------------------------------------------

ensure_group() {
  groupName="sg-${APP_NAME}-postgres-admins"

  groupObjectId=$(az ad group list --display-name "${groupName}" --query "[0].id" --output tsv --only-show-errors)

  if [[ -z "${groupObjectId}" ]]; then
    log "Creating security group ${groupName}..."
    groupObjectId=$(az ad group create --display-name "${groupName}" --mail-nickname "${groupName}" \
      --query id --output tsv --only-show-errors)
    log "Created ${groupName} — Object ID: ${groupObjectId}"
  else
    log "Security group ${groupName} already exists — Object ID: ${groupObjectId}"
  fi
}

add_current_principal() {
  local oid
  if [[ "$(az account show --query user.type --output tsv)" == "servicePrincipal" ]]; then
    oid=$(az ad sp show --id "$(az account show --query user.name --output tsv)" --query id --output tsv --only-show-errors)
  else
    oid=$(az ad signed-in-user show --query id --output tsv --only-show-errors)
  fi
  add_member "${oid}"
}

add_sp_member() {
  [[ -n "${MEMBER_SP_APP_ID}" ]] || return 0

  local oid
  oid=$(az ad sp show --id "${MEMBER_SP_APP_ID}" --query id --output tsv --only-show-errors)
  add_member "${oid}"
}

add_member() {
  local memberOid="${1:?member object id required}"

  local isMember
  isMember=$(az ad group member check --group "${groupObjectId}" --member-id "${memberOid}" \
    --query value --output tsv --only-show-errors 2>/dev/null || echo false)

  if [[ "${isMember}" == "true" ]]; then
    log "Principal ${memberOid} is already a member of ${groupName}"
  else
    log "Adding principal ${memberOid} to ${groupName}..."
    az ad group member add --group "${groupObjectId}" --member-id "${memberOid}" --only-show-errors
  fi
}

# ---------------------------------------------------------------------------
# outputs
# ---------------------------------------------------------------------------

print_outputs() {
  log ""
  log "--- Complete ---"
  echo "POSTGRES_ADMIN_GROUP_OBJECT_ID=\"${groupObjectId}\""
  echo "POSTGRES_ADMIN_GROUP_NAME=\"${groupName}\""
}

main "$@"
