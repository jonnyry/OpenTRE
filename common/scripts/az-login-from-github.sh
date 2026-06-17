#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"

# Logs in to Azure using a GitHub Actions OIDC federated token, then sets the
# active subscription. Requires ACTIONS_ID_TOKEN_REQUEST_URL and
# ACTIONS_ID_TOKEN_REQUEST_TOKEN in the environment (injected automatically by
# the GitHub Actions runner when id-token: write is granted). Azure credentials
# are loaded from the manifest file.

main() {
  log::banner "deploy/az-login-from-github.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

  : "${ACTIONS_ID_TOKEN_REQUEST_URL:?not set}"
  : "${ACTIONS_ID_TOKEN_REQUEST_TOKEN:?not set}"
  : "${AZURE_SP_CLIENT_ID_GITHUB:?not set}"
  : "${AZURE_TENANT_ID:?not set}"
  : "${AZURE_SUBSCRIPTION_ID:?not set}"

  log::h1 "Fetching OIDC token"
  local OIDC_TOKEN

  OIDC_TOKEN=$(curl -sH "Authorization: Bearer ${ACTIONS_ID_TOKEN_REQUEST_TOKEN}" \
    "${ACTIONS_ID_TOKEN_REQUEST_URL}&audience=api://AzureADTokenExchange" | jq -r .value)

  log::h1 "Logging in to Azure"
  az login \
    --federated-token "${OIDC_TOKEN}" \
    --service-principal \
    --username "${AZURE_SP_CLIENT_ID_GITHUB}" \
    --tenant "${AZURE_TENANT_ID}" \
    --output none

  log::h1 "Setting subscription"
  az account set --subscription "${AZURE_SUBSCRIPTION_ID}"

  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"
}

main
