#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# enable-core-keyvault-access.sh
#
# Enables public network access to the core Key Vault
#
# WARNING: Do not use on production systems!
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"


function main() {

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "CORE_RESOURCE_GROUP_NAME" \
    "CORE_KEYVAULT_NAME" \

  log::h1 "Enabling public network access to Key Vault ${CORE_KEYVAULT_NAME}"

  az::run keyvault update --name "$CORE_KEYVAULT_NAME" --public-network-access Enabled --default-action Allow --output none

}

main "$@"
