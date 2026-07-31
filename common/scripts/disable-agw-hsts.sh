#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# disable-agw-hsts.sh
#
# Disables the Strict-Transport-Security rewrite rule on the core
# Application Gateway.
# Useful for test systems only where you have exceeded the Lets Encrypt
# rate limit and need to disable HSTS while you wait for the limit to reset.
#
# WARNING: Not for use on production systems!
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"

function main() {

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "CORE_APP_GATEWAY_NAME" \
    "CORE_RESOURCE_GROUP_NAME"

  log::h1 "Disabling HSTS on Application Gateway ${CORE_APP_GATEWAY_NAME}"
  az::run network application-gateway rewrite-rule delete \
    --gateway-name "${CORE_APP_GATEWAY_NAME}" \
    --resource-group "${CORE_RESOURCE_GROUP_NAME}" \
    --rule-set-name security-headers-rewrite-rule \
    --name Strict-Transport-Security

}

main "$@"
