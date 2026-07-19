#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# enable-postgres-access.sh
#
# Enables access to the PostgreSQL database on the core
# Application Gateway.
# Useful for test systems only where you need to allow access to the database.
# WARNING: Not for use on production systems!
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"

readonly _POSTGRES_FW_RULE_NAME="deployment-access"

function main() {

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "CORE_RESOURCE_GROUP_NAME" \
    "POSTGRES_SERVER_NAME" \

  log::h1 "Enabling public network access to Postgres server ${POSTGRES_SERVER_NAME}"

  local PUBLIC_NETWORK_ACCESS_ENABLED
  PUBLIC_NETWORK_ACCESS_ENABLED=$(az::run --quiet postgres flexible-server show \
    --resource-group "$CORE_RESOURCE_GROUP_NAME" \
    --name "$POSTGRES_SERVER_NAME" \
    --query "network.publicNetworkAccess" \
    --output tsv)

  if [[ "$PUBLIC_NETWORK_ACCESS_ENABLED" == "Enabled" ]]; then
    echo -e " Public network access already enabled"
  else
    echo -e " Enabling public network access"

    az::run postgres flexible-server update \
      --resource-group "$CORE_RESOURCE_GROUP_NAME" \
      --name "$POSTGRES_SERVER_NAME" \
      --public-access Enabled \
      --output none
  fi

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  log::h1 "Adding IP ${MY_IP} to Postgres firewall"

  local FW_RULE_IP_ADDRESS
  FW_RULE_IP_ADDRESS=$(az::run --quiet postgres flexible-server firewall-rule list \
    --resource-group "$CORE_RESOURCE_GROUP_NAME" \
    --server-name "$POSTGRES_SERVER_NAME" \
    --query "[?name=='$_POSTGRES_FW_RULE_NAME'].startIpAddress" \
    --output tsv)

  if [[ -z "$FW_RULE_IP_ADDRESS" ]]; then
    echo -e " Adding ${_POSTGRES_FW_RULE_NAME} firewall rule for ${MY_IP}"

    az::run postgres flexible-server firewall-rule create \
      --resource-group "$CORE_RESOURCE_GROUP_NAME" \
      --server-name "$POSTGRES_SERVER_NAME" \
      --name "$_POSTGRES_FW_RULE_NAME" \
      --start-ip-address "$MY_IP" \
      --output none

  elif [[ "$FW_RULE_IP_ADDRESS" != "$MY_IP" ]]; then
    echo -e " Updating ${_POSTGRES_FW_RULE_NAME} firewall rule to ${MY_IP}"

    az::run postgres flexible-server firewall-rule update \
      --resource-group "$CORE_RESOURCE_GROUP_NAME" \
      --server-name "$POSTGRES_SERVER_NAME" \
      --name "$_POSTGRES_FW_RULE_NAME" \
      --start-ip-address "$MY_IP" \
      --end-ip-address "$MY_IP" \
      --output none

  else
    echo -e " Firewall rule ${_POSTGRES_FW_RULE_NAME} already exists for ${MY_IP}"
  fi


}

main "$@"
