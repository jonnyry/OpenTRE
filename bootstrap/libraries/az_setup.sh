#!/usr/bin/env bash
# libraries/az_setup.sh
#
# Creates resource groups, managed identities, RBAC assignments, and
# OIDC federation for GitHub Actions. Appends output values to manifest.
#
# Requires: az CLI, logged in with sufficient permissions.
#
# Usage:
#   az_setup.sh --manifest <path>

set -euo pipefail

# ---------------------------------------------------------------------------
# Args
# ---------------------------------------------------------------------------

MANIFEST=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --manifest) MANIFEST="$2"; shift 2 ;;
    *) echo "ERROR: Unknown argument: $1"; exit 1 ;;
  esac
done

if [[ -z "$MANIFEST" ]]; then
  echo "ERROR: --manifest is required."
  echo "Usage: az_setup.sh --manifest <path>"
  exit 1
fi

if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: $MANIFEST not found. Run build_manifest.py first."
  exit 1
fi

# shellcheck source=/dev/null
source "$MANIFEST"

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

main() {
  echo "Starting OpenTRE Azure setup..."
  echo ""

  check_az_login

  echo "--- Resource groups ---"
  create_resource_group "$RESOURCE_GROUP_CORE"
  create_resource_group "$RESOURCE_GROUP_DEPLOY"
  echo ""

  echo "--- Managed identities ---"
  create_identity "$AZ_IDENTITY_GITHUB"       "$RESOURCE_GROUP_DEPLOY"
  create_identity "$AZ_IDENTITY_DEPLOY"       "$RESOURCE_GROUP_DEPLOY"
  create_identity "$AZ_IDENTITY_APPLICATION"  "$RESOURCE_GROUP_CORE"
  echo ""

  echo "--- Retrieving identity details ---"
  retrieve_identity_details
  echo "  DONE"
  echo ""

  echo "--- RBAC assignments ---"
  assign_role_if_missing "$AZ_IDENTITY_GITHUB_PRINCIPAL_ID"       "Owner"       "$DEPLOY_RG_ID"       "$AZ_IDENTITY_GITHUB"
  assign_role_if_missing "$AZ_IDENTITY_DEPLOY_PRINCIPAL_ID"       "Owner"       "$CORE_RG_ID"         "$AZ_IDENTITY_DEPLOY"
  assign_role_if_missing "$AZ_IDENTITY_APPLICATION_PRINCIPAL_ID"  "Contributor" "$SUBSCRIPTION_SCOPE" "$AZ_IDENTITY_APPLICATION"
  echo ""

  echo "--- OIDC federation ---"
  create_oidc_federation
  echo ""

  echo "--- Updating manifest ---"
  update_manifest
  echo "  Done"
  echo ""

  echo "Azure setup complete."
  echo ""
}

# ---------------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------------

check_az_login() {
  if ! az account show &>/dev/null; then
    echo "ERROR: Not logged in to Azure. Run 'az login' first."
    exit 1
  fi

  local CURRENT_SUB
  CURRENT_SUB=$(az account show --query "id" --output tsv)

  if [[ "$CURRENT_SUB" != "$AZ_SUBSCRIPTION" ]]; then
    echo "ERROR: Active subscription ($CURRENT_SUB) does not match config ($AZ_SUBSCRIPTION)."
    echo "       Run: az account set --subscription $AZ_SUBSCRIPTION"
    exit 1
  fi
}

create_resource_group() {
  local NAME=$1

  echo "  CREATE RG $NAME"
  az group create \
    --name "$NAME" \
    --location "$AZ_LOCATION" \
    --output none
}

create_identity() {
  local NAME=$1
  local RG=$2

  echo "  CREATE IDENTITY $NAME"
  az identity create \
    --name "$NAME" \
    --resource-group "$RG" \
    --output none
}

retrieve_identity_details() {
  get_identity_field() {
    local NAME=$1
    local RG=$2
    local FIELD=$3
    az identity show --name "$NAME" --resource-group "$RG" --query "$FIELD" --output tsv
  }

  AZ_IDENTITY_GITHUB_CLIENT_ID=$(get_identity_field        "$AZ_IDENTITY_GITHUB"       "$RESOURCE_GROUP_DEPLOY" "clientId")
  AZ_IDENTITY_GITHUB_PRINCIPAL_ID=$(get_identity_field     "$AZ_IDENTITY_GITHUB"       "$RESOURCE_GROUP_DEPLOY" "principalId")
  AZ_IDENTITY_DEPLOY_CLIENT_ID=$(get_identity_field        "$AZ_IDENTITY_DEPLOY"       "$RESOURCE_GROUP_DEPLOY" "clientId")
  AZ_IDENTITY_DEPLOY_PRINCIPAL_ID=$(get_identity_field     "$AZ_IDENTITY_DEPLOY"       "$RESOURCE_GROUP_DEPLOY" "principalId")
  AZ_IDENTITY_APPLICATION_CLIENT_ID=$(get_identity_field   "$AZ_IDENTITY_APPLICATION"  "$RESOURCE_GROUP_CORE"   "clientId")
  AZ_IDENTITY_APPLICATION_PRINCIPAL_ID=$(get_identity_field "$AZ_IDENTITY_APPLICATION" "$RESOURCE_GROUP_CORE"   "principalId")

  DEPLOY_RG_ID=$(az group show --name "$RESOURCE_GROUP_DEPLOY" --query "id" --output tsv)
  CORE_RG_ID=$(az group show   --name "$RESOURCE_GROUP_CORE"   --query "id" --output tsv)
  SUBSCRIPTION_SCOPE="/subscriptions/$AZ_SUBSCRIPTION"
}

assign_role_if_missing() {
  local PRINCIPAL_ID=$1
  local ROLE=$2
  local SCOPE=$3
  local LABEL=$4

  local COUNT
  COUNT=$(az role assignment list \
    --assignee "$PRINCIPAL_ID" \
    --role "$ROLE" \
    --scope "$SCOPE" \
    --query "length(@)" \
    --output tsv 2>/dev/null)

  if [[ "$COUNT" -gt 0 ]]; then
    echo "  SKIP   $LABEL: $ROLE (already assigned)"
  else
    echo "  ASSIGN $LABEL: $ROLE"
    az role assignment create \
      --assignee-object-id "$PRINCIPAL_ID" \
      --assignee-principal-type ServicePrincipal \
      --role "$ROLE" \
      --scope "$SCOPE" \
      --output none
  fi
}

create_oidc_federation() {
  local FEDERATED_NAME="github-oidc-${GITHUB_ENV}"
  local FEDERATED_SUBJECT="repo:${GITHUB_OWNER}/${GITHUB_REPO}:environment:${GITHUB_ENV}"

  local EXISTING
  EXISTING=$(az identity federated-credential list \
    --identity-name "$AZ_IDENTITY_GITHUB" \
    --resource-group "$RESOURCE_GROUP_DEPLOY" \
    --query "[?name=='$FEDERATED_NAME'].name" \
    --output tsv 2>/dev/null)

  if [[ -n "$EXISTING" ]]; then
    echo "  SKIP   $FEDERATED_NAME (already exists)"
  else
    echo "  CREATE $FEDERATED_NAME"
    echo "         subject: $FEDERATED_SUBJECT"
    az identity federated-credential create \
      --name "$FEDERATED_NAME" \
      --identity-name "$AZ_IDENTITY_GITHUB" \
      --resource-group "$RESOURCE_GROUP_DEPLOY" \
      --issuer "https://token.actions.githubusercontent.com" \
      --subject "$FEDERATED_SUBJECT" \
      --audiences "api://AzureADTokenExchange" \
      --output none
  fi
}

update_manifest() {
  append_or_replace() {
    local KEY=$1
    local VALUE=$2

    if grep -q "^${KEY}=" "$MANIFEST"; then
      sed -i "s|^${KEY}=.*|${KEY}=${VALUE}|" "$MANIFEST"
    else
      echo "${KEY}=${VALUE}" >> "$MANIFEST"
    fi
  }

  append_or_replace "AZ_IDENTITY_GITHUB_CLIENT_ID"         "$AZ_IDENTITY_GITHUB_CLIENT_ID"
  append_or_replace "AZ_IDENTITY_GITHUB_PRINCIPAL_ID"      "$AZ_IDENTITY_GITHUB_PRINCIPAL_ID"
  append_or_replace "AZ_IDENTITY_DEPLOY_CLIENT_ID"         "$AZ_IDENTITY_DEPLOY_CLIENT_ID"
  append_or_replace "AZ_IDENTITY_DEPLOY_PRINCIPAL_ID"      "$AZ_IDENTITY_DEPLOY_PRINCIPAL_ID"
  append_or_replace "AZ_IDENTITY_APPLICATION_CLIENT_ID"    "$AZ_IDENTITY_APPLICATION_CLIENT_ID"
  append_or_replace "AZ_IDENTITY_APPLICATION_PRINCIPAL_ID" "$AZ_IDENTITY_APPLICATION_PRINCIPAL_ID"
}

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

main