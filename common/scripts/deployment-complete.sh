#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# deployment-complete.sh
#
# Final step of `make all`. Prints where to find the freshly deployed TRE.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"
source "${SCRIPT_DIR}/../libraries/opentre.sh"

function main() {
  log::banner "deployment-complete.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "OPENTREID" \
    "AZURE_LOCATION" \
    "AZURE_SUBSCRIPTION_ID" \
    "CORE_RESOURCE_GROUP_NAME" \
    "MGMT_RESOURCE_GROUP_NAME"

  local TRE_URL
  TRE_URL=$(opentre::determine_tre_url "$OPENTREID" "$AZURE_LOCATION")

  local SEPARATOR
  SEPARATOR="========================================================================================="

  echo ""
  log::bluebold "${SEPARATOR}"
  log::h1 "✅ Open TRE is deployed"

  echo ""
  echo " TRE ID:                ${OPENTREID}"
  echo " Location:              ${AZURE_LOCATION}"
  echo " Subscription:          ${AZURE_SUBSCRIPTION_ID}"
  echo " Core resource group:   ${CORE_RESOURCE_GROUP_NAME}"
  echo " Mgmt resource group:   ${MGMT_RESOURCE_GROUP_NAME}"

  echo ""
  log::body "Navigate to the URL below to get started."
  log::body "The certificate is self-signed until you run 'make letsencrypt' to request a trusted one."
  echo ""
  log::bluebold " ${TRE_URL}"
  echo ""

  log::bluebold "${SEPARATOR}"
}

main "$@"
