#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Key Vault firewall management
#
# Provides three levels of control:
#
#   kv::add_network_exception <kv-name>  - open, and register an EXIT trap to
#                                          close again when the calling script
#                                          exits - but only if it was closed to
#                                          begin with. A vault that was already
#                                          open is left open, so an explicit
#                                          unlock survives the script.
#   kv::open  <kv-name>                  - open, no trap. The caller owns
#                                          closing it. Use when the window spans
#                                          more than one script.
#   kv::close <kv-name>                  - close.
#   kv::get_state <kv-name>              - echo open | closed | absent.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

function kv::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(kv::get_script_dir)/az.sh"
source "$(kv::get_script_dir)/bash.sh"
source "$(kv::get_script_dir)/log.sh"


function kv::add_network_exception() {
  local KV_NAME="${1:?KV_NAME not set}"

  local STATE
  STATE=$(kv::get_state "$KV_NAME")

  # Refuse to guess. If the state could not be read we cannot tell whether we
  # would be closing something an explicit unlock deliberately left open.
  if [[ "$STATE" == "unknown" ]]; then
    log::error "Could not determine the network state of key vault $KV_NAME - refusing to continue."
    return 1
  fi

  # Only take responsibility for closing if we are the one opening it. A vault
  # that is already open was opened deliberately - by an explicit unlock, or by
  # another script in the same operation - so leave it as we found it. Without
  # this, any script closes the perimeter on exit and an explicit unlock cannot
  # span more than one script.
  if [[ "$STATE" == "open" ]]; then
    echo -e "Key vault $KV_NAME was already open - leaving it open"
  else
    bash::add_exit_trap "kv::remove_network_exception '$KV_NAME'"
  fi

  # Always run, even when already open: it confirms reachability from this
  # machine rather than assuming it.
  kv::open "$KV_NAME"
}

function kv::open() {
  local KV_NAME="${1:?KV_NAME not set}"

  # Already open means already reachable, and the poll below is the expensive
  # part - there is nothing left to wait for. Without this every script that
  # opens the perimeter re-polls what an earlier unlock already confirmed.
  if [[ "$(kv::get_state "$KV_NAME")" == "open" ]]; then
    echo -e "Key vault $KV_NAME is already open"
    return 0
  fi

  echo -e "Opening public network access to key vault $KV_NAME..."

  if ! kv::does_kv_exist "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run keyvault update --name "$KV_NAME" --public-network-access Enabled --default-action Allow --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=15
  local CONSECUTIVE_SUCCESSES=0
  local REQUIRED_SUCCESSES=3

  while true; do

    local KV_OUTPUT

    if KV_OUTPUT=$(az::run keyvault secret list --vault-name "$KV_NAME" --query '[].name' --output tsv 2>&1); then
      CONSECUTIVE_SUCCESSES=$(( CONSECUTIVE_SUCCESSES + 1 ))
      if [ $CONSECUTIVE_SUCCESSES -ge $REQUIRED_SUCCESSES ]; then
        echo -e " Key vault $KV_NAME is now accessible"
        break
      fi
      echo " Key vault $KV_NAME accessible ($CONSECUTIVE_SUCCESSES/$REQUIRED_SUCCESSES). Waiting for network rules to fully propagate..."
      sleep 5
      continue
    fi

    CONSECUTIVE_SUCCESSES=0

    if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
      log::error "Could not open key vault $KV_NAME"
      echo -e "Unable to access key vault $KV_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$KV_OUTPUT\n"

      # return, not exit: callers opening several resources need to attempt them
      # all and report at the end rather than dying part way through.
      return 1
    fi

    echo " Unable to access key vault $KV_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function kv::remove_network_exception() {
  kv::close "$@"
}

function kv::close() {
  local KV_NAME="${1:?KV_NAME required}"

  echo -e "Closing public network access to key vault $KV_NAME..."

  if ! kv::does_kv_exist "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if kv::is_kv_rg_deleting "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run keyvault update --name "$KV_NAME" --public-network-access Enabled --default-action Deny --output none
  echo -e " Public network access closed\n"
}

# Echoes the current perimeter state: open, closed, absent, or unknown.
# Deliberately quiet - callers use this to render status tables.
#
# "unknown" is a distinct answer on purpose. A failed az call is not evidence
# that a vault is absent - an expired token or a transient control-plane error
# fails the same way, and az does not distinguish them: a missing vault and an
# unrecognised subscription both exit 1, and both say "not found" on stderr.
# Reporting either as "absent" would make lock-status read as safe while the
# real state went unread. So absence is confirmed separately with a list query,
# which returns empty for a missing vault rather than failing.
function kv::get_state() {
  local KV_NAME="${1:?KV_NAME not set}"

  local KV_JSON
  if KV_JSON=$(az::run --quiet keyvault show \
        --name "$KV_NAME" \
        --query "{ publicNetworkAccess: properties.publicNetworkAccess, defaultAction: properties.networkAcls.defaultAction }" \
        --output json 2>/dev/null); then

    local PUBLIC_ACCESS DEFAULT_ACTION
    PUBLIC_ACCESS=$(jq -r '.publicNetworkAccess // empty' <<< "$KV_JSON")
    DEFAULT_ACTION=$(jq -r '.defaultAction // empty' <<< "$KV_JSON")

    if [[ "$PUBLIC_ACCESS" == "Disabled" || "$DEFAULT_ACTION" == "Deny" ]]; then
      echo "closed"
    else
      echo "open"
    fi
    return 0
  fi

  local FOUND
  if ! FOUND=$(az::run --quiet keyvault list --query "[?name=='${KV_NAME}'].id" --output tsv 2>/dev/null); then
    echo "unknown"
  elif [[ -z "$FOUND" ]]; then
    echo "absent"
  else
    echo "unknown"   # it exists, but its state could not be read
  fi
}


function kv::does_kv_exist() {

  local KV_NAME="$1"

  if [[ -z $(az::run --quiet keyvault list --query "[?name=='$KV_NAME'].id" --output tsv 2>/dev/null) ]]; then
    echo -e " Key vault $KV_NAME not found\n"
    return 1
  fi

  return 0
}

function kv::is_kv_rg_deleting() {

  local KV_NAME="$1"

  local KV_RG_NAME
  KV_RG_NAME=$(az::run --quiet keyvault show --name "$KV_NAME" --query "resourceGroup" --output tsv)

  if [[ $(az::run --quiet group show --name "${KV_RG_NAME}" --query "properties.provisioningState" --output tsv) == "Deleting" ]]; then
    echo -e " Resource group ${KV_RG_NAME} is being deleted\n"
    return 0
  fi

  return 1
}
