#!/bin/bash

# ---------------------------------------------------------------------------
# Library: PostgreSQL Flexible Server firewall management
#
# The Postgres server is otherwise private-endpoint-only (public network access
# disabled, no standing firewall rules); this opens a pinhole just for the
# deploy agent while data-plane migrations run, then closes it.
#
# Provides three levels of control:
#
#   pg::add_network_exception <server> <rg> <fqdn> - open, and register an EXIT
#                                          trap to close again when the calling
#                                          script exits (even on failure) - but
#                                          only if it was closed to begin with.
#                                          A server that was already open is
#                                          left open, so an explicit unlock
#                                          survives the script.
#   pg::open  <server> <rg> [fqdn]       - open, no trap. The caller owns
#                                          closing it. Supply fqdn to also wait
#                                          for data-plane connectivity; omit it
#                                          to avoid requiring a psql client.
#   pg::close <server> <rg>              - close.
#   pg::get_state <server> <rg>          - echo open | closed | absent.
#
# Source this library alongside the other libraries.
# ---------------------------------------------------------------------------

function pg::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(pg::get_script_dir)/az.sh"
source "$(pg::get_script_dir)/bash.sh"
source "$(pg::get_script_dir)/log.sh"

readonly _POSTGRES_FW_RULE_NAME="deployment-access"


function pg::add_network_exception() {
  local POSTGRES_SERVER_NAME="${1:?POSTGRES_SERVER_NAME not set}"
  local POSTGRES_RG="${2:?POSTGRES_RG not set}"
  local POSTGRES_FQDN="${3:?POSTGRES_FQDN not set}"

  # Only take responsibility for closing if we are the one opening it. A server
  # that is already open was opened deliberately - by an explicit unlock, or by
  # another script in the same operation - so leave it as we found it. Without
  # this, any script closes the perimeter on exit and an explicit unlock cannot
  # span more than one script.
  if [[ "$(pg::get_state "$POSTGRES_SERVER_NAME" "$POSTGRES_RG")" == "open" ]]; then
    echo -e "Postgres $POSTGRES_SERVER_NAME was already open - leaving it open"
  else
    bash::add_exit_trap "pg::remove_network_exception '$POSTGRES_SERVER_NAME' '$POSTGRES_RG'"
  fi

  # Always run, even when already open. Public network access being enabled does
  # not imply a firewall rule exists for this machine's IP - get_state only reads
  # the former - and pg::open is also what waits for data-plane connectivity.
  pg::open "$POSTGRES_SERVER_NAME" "$POSTGRES_RG" "$POSTGRES_FQDN"
}

# POSTGRES_FQDN is optional. When supplied, additionally waits for data-plane
# connectivity via psql; omit it to open the pinhole without needing a psql
# client on the calling machine.
function pg::open() {
  local POSTGRES_SERVER_NAME="${1:?POSTGRES_SERVER_NAME not set}"
  local POSTGRES_RG="${2:?POSTGRES_RG not set}"
  local POSTGRES_FQDN="${3:-}"

  echo -e "Opening public network access to postgres $POSTGRES_SERVER_NAME..."

  if ! pg::does_pg_exist "$POSTGRES_SERVER_NAME" "$POSTGRES_RG"; then
    return 0   # don't cause outer sourced script to fail
  fi

  # Unlike the other resources, "open" here is not enough to conclude the server
  # is reachable - public network access says nothing about whether a firewall
  # rule exists for this machine's IP. So both are always checked, and only the
  # connectivity poll is skipped when neither had to change.
  local CHANGED=false

  if pg::is_public_network_access_enabled "$POSTGRES_SERVER_NAME" "$POSTGRES_RG"; then
    echo -e " Public network access already enabled"
  else
    echo -e " Enabling public network access"

    az::run postgres flexible-server update \
      --resource-group "$POSTGRES_RG" \
      --name "$POSTGRES_SERVER_NAME" \
      --public-access Enabled \
      --output none

    CHANGED=true
  fi

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  local FW_RULE_IP_ADDRESS
  FW_RULE_IP_ADDRESS=$(az::run --quiet postgres flexible-server firewall-rule list \
    --resource-group "$POSTGRES_RG" \
    --server-name "$POSTGRES_SERVER_NAME" \
    --query "[?name=='$_POSTGRES_FW_RULE_NAME'].startIpAddress" \
    --output tsv)

  if [[ -z "$FW_RULE_IP_ADDRESS" ]]; then
    echo -e " Adding ${_POSTGRES_FW_RULE_NAME} firewall rule for ${MY_IP}"

    az::run postgres flexible-server firewall-rule create \
      --resource-group "$POSTGRES_RG" \
      --server-name "$POSTGRES_SERVER_NAME" \
      --name "$_POSTGRES_FW_RULE_NAME" \
      --start-ip-address "$MY_IP" \
      --output none

    CHANGED=true

  elif [[ "$FW_RULE_IP_ADDRESS" != "$MY_IP" ]]; then
    echo -e " Updating ${_POSTGRES_FW_RULE_NAME} firewall rule to ${MY_IP}"

    az::run postgres flexible-server firewall-rule update \
      --resource-group "$POSTGRES_RG" \
      --server-name "$POSTGRES_SERVER_NAME" \
      --name "$_POSTGRES_FW_RULE_NAME" \
      --start-ip-address "$MY_IP" \
      --end-ip-address "$MY_IP" \
      --output none

    CHANGED=true

  else
    echo -e " Firewall rule ${_POSTGRES_FW_RULE_NAME} already exists for ${MY_IP}"
  fi

  # Nothing changed means the pinhole was already in place and already working,
  # so there is nothing to wait to propagate.
  if [[ -n "$POSTGRES_FQDN" && "$CHANGED" == true ]]; then
    pg::wait_for_connectivity "$POSTGRES_FQDN"
  fi

  echo -e " Postgres $POSTGRES_SERVER_NAME is now accessible"
}

function pg::wait_for_connectivity() {
  local POSTGRES_FQDN="${1:?POSTGRES_FQDN not set}"

  local ATTEMPT=1
  local MAX_ATTEMPTS=20
  local CONSECUTIVE_SUCCESSES=0
  local REQUIRED_SUCCESSES=3

  while true; do

    local PGSQL_OUTPUT

    if PGSQL_OUTPUT=$(pg::probe_connection "$POSTGRES_FQDN"); then
      CONSECUTIVE_SUCCESSES=$(( CONSECUTIVE_SUCCESSES + 1 ))
      if [ $CONSECUTIVE_SUCCESSES -ge $REQUIRED_SUCCESSES ]; then
        echo -e " Postgres $POSTGRES_FQDN is now reachable"
        break
      fi
      echo " Postgres $POSTGRES_FQDN reachable ($CONSECUTIVE_SUCCESSES/$REQUIRED_SUCCESSES). Waiting for network rules to fully propagate..."
      sleep 5
      continue
    fi

    CONSECUTIVE_SUCCESSES=0

    if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
      echo -e "Could not confirm network connectivity to postgres $POSTGRES_FQDN"
      echo -e "Unable to reach $POSTGRES_FQDN after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$PGSQL_OUTPUT\n"
      exit 1
    fi

    echo " Unable to reach $POSTGRES_FQDN after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done
}

function pg::probe_connection() {
  local POSTGRES_FQDN="${1:?POSTGRES_FQDN not set}"

  local OUTPUT
  if OUTPUT=$(PGPASSWORD="unused-probe-password" PGCONNECT_TIMEOUT=5 \
      psql "host=${POSTGRES_FQDN} port=5432 dbname=postgres sslmode=require user=opentre-network-probe" \
      -tAc "SELECT 1" < /dev/null 2>&1); then
    return 0
  fi

  echo "${OUTPUT}"

  [[ "$OUTPUT" == *FATAL* ]]
}


function pg::remove_network_exception() {
  pg::close "$@"
}

# Note: this disables public network access but deliberately leaves the
# deployment firewall rule in place - it is inert while public access is off,
# and keeping it avoids re-adding it on every open.
function pg::close() {
  local POSTGRES_SERVER_NAME="${1:?POSTGRES_SERVER_NAME required}"
  local POSTGRES_RG="${2:?POSTGRES_RG required}"

  echo -e "Closing public network access to postgres $POSTGRES_SERVER_NAME..."

  if ! pg::does_pg_exist "$POSTGRES_SERVER_NAME" "$POSTGRES_RG"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if pg::is_postgres_rg_deleting "$POSTGRES_RG"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if ! pg::is_public_network_access_enabled "$POSTGRES_SERVER_NAME" "$POSTGRES_RG"; then
    echo -e " Public network access already disabled"
  else
    echo -e " Disabling public network access"

    az::run postgres flexible-server update \
      --resource-group "$POSTGRES_RG" \
      --name "$POSTGRES_SERVER_NAME" \
      --public-access Disabled \
      --output none
  fi

  echo -e " Public network access closed\n"
}

# Echoes the current perimeter state: open, closed, or absent.
# Deliberately quiet - callers use this to render status tables.
function pg::get_state() {
  local POSTGRES_SERVER_NAME="${1:?POSTGRES_SERVER_NAME not set}"
  local POSTGRES_RG="${2:?POSTGRES_RG not set}"

  # A missing server or resource group makes az exit non-zero. Callers run under
  # errexit with inherit_errexit, so without the || the command substitution this
  # function runs in would die here rather than reporting "absent".
  local PUBLIC_NETWORK_ACCESS
  PUBLIC_NETWORK_ACCESS=$(az::run --quiet postgres flexible-server show \
    --resource-group "$POSTGRES_RG" \
    --name "$POSTGRES_SERVER_NAME" \
    --query "network.publicNetworkAccess" \
    --output tsv 2>/dev/null) || PUBLIC_NETWORK_ACCESS=""

  if [[ -z "$PUBLIC_NETWORK_ACCESS" ]]; then
    echo "absent"
  elif [[ "$PUBLIC_NETWORK_ACCESS" == "Enabled" ]]; then
    echo "open"
  else
    echo "closed"
  fi
}

function pg::is_public_network_access_enabled() {
  local POSTGRES_SERVER_NAME="${1:?POSTGRES_SERVER_NAME not set}"
  local POSTGRES_RG="${2:?POSTGRES_RG not set}"

  local PUBLIC_NETWORK_ACCESS_ENABLED
  PUBLIC_NETWORK_ACCESS_ENABLED=$(az::run --quiet postgres flexible-server show \
    --resource-group "$POSTGRES_RG" \
    --name "$POSTGRES_SERVER_NAME" \
    --query "network.publicNetworkAccess" \
    --output tsv)

  [[ "$PUBLIC_NETWORK_ACCESS_ENABLED" == "Enabled" ]]
}

function pg::does_pg_exist() {

  local POSTGRES_SERVER_NAME="$1"
  local POSTGRES_RG="$2"

  if [[ -z $(az::run --quiet postgres flexible-server show \
    --name "$POSTGRES_SERVER_NAME" \
    --resource-group "$POSTGRES_RG" \
    --query "id" \
    --output tsv 2>/dev/null) ]]; then

    echo -e " Postgres server $POSTGRES_SERVER_NAME not found\n"
    return 1
  fi

  return 0
}

function pg::is_postgres_rg_deleting() {

  local POSTGRES_RG="$1"

  if [[ $(az::run --quiet group show --name "${POSTGRES_RG}" --query "properties.provisioningState" --output tsv) == "Deleting" ]]; then
    echo -e " Resource group ${POSTGRES_RG} is being deleted\n"
    return 0
  fi

  return 1
}
