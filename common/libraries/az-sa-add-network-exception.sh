#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Storage Account firewall management
#
# Provides three levels of control:
#
#   sa::add_network_exception <sa-name>  - open, and register an EXIT trap to
#                                          close again when the calling script
#                                          exits - but only if it was closed to
#                                          begin with. An account that was
#                                          already open is left open, so an
#                                          explicit unlock survives the script.
#   sa::open  <sa-name>                  - open, no trap. The caller owns
#                                          closing it. Use when the window spans
#                                          more than one script.
#   sa::close <sa-name>                  - close.
#   sa::get_state <sa-name>              - echo open | closed | absent.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

function sa::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(sa::get_script_dir)/az.sh"
source "$(sa::get_script_dir)/bash.sh"
source "$(sa::get_script_dir)/log.sh"


function sa::add_network_exception() {
  local SA_NAME="${1:?SA_NAME not set}"

  local STATE
  STATE=$(sa::get_state "$SA_NAME")

  # Refuse to guess. If the state could not be read we cannot tell whether we
  # would be closing something an explicit unlock deliberately left open.
  if [[ "$STATE" == "unknown" ]]; then
    log::error "Could not determine the network state of storage account $SA_NAME - refusing to continue."
    return 1
  fi

  # Only take responsibility for closing if we are the one opening it. An
  # account that is already open was opened deliberately - by an explicit
  # unlock, or by another script in the same operation - so leave it as we found
  # it. Without this, any script closes the perimeter on exit and an explicit
  # unlock cannot span more than one script.
  if [[ "$STATE" == "open" ]]; then
    echo -e "Storage account $SA_NAME was already open - leaving it open"
  else
    bash::add_exit_trap "sa::remove_network_exception '$SA_NAME'"
  fi

  # Always run, even when already open: it confirms reachability from this
  # machine rather than assuming it.
  sa::open "$SA_NAME"
}

function sa::open() {
  local SA_NAME="${1:?SA_NAME not set}"

  # Already open means already reachable, and the poll below is the expensive
  # part - there is nothing left to wait for. Without this every script that
  # opens the perimeter re-polls what an earlier unlock already confirmed.
  if [[ "$(sa::get_state "$SA_NAME")" == "open" ]]; then
    echo -e "Storage account $SA_NAME is already open"
    return 0
  fi

  echo -e "Opening public network access to storage account $SA_NAME..."

  if ! sa::does_sa_exist "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run storage account update --name "$SA_NAME" --public-network-access Enabled --default-action Allow --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=20
  local CONSECUTIVE_SUCCESSES=0
  local REQUIRED_SUCCESSES=5

  while true; do

    local SA_OUTPUT

    if SA_OUTPUT=$(az::run storage container list --account-name "$SA_NAME" --auth-mode login --query '[].name' --output tsv 2>&1); then
      CONSECUTIVE_SUCCESSES=$(( CONSECUTIVE_SUCCESSES + 1 ))
      if [ $CONSECUTIVE_SUCCESSES -ge $REQUIRED_SUCCESSES ]; then
        echo -e " Storage account $SA_NAME is now accessible"
        break
      fi
      echo " Storage account $SA_NAME accessible ($CONSECUTIVE_SUCCESSES/$REQUIRED_SUCCESSES). Waiting for network rules to fully propagate..."
      sleep 5
      continue
    fi

    CONSECUTIVE_SUCCESSES=0

    if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
      log::error "Could not open storage account $SA_NAME"
      echo -e "Unable to access storage account $SA_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$SA_OUTPUT\n"

      # return, not exit: callers opening several resources need to attempt them
      # all and report at the end rather than dying part way through.
      return 1
    fi

    echo " Unable to access storage account $SA_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function sa::remove_network_exception() {
  sa::close "$@"
}

function sa::close() {
  local SA_NAME="${1:?SA_NAME not set}"

  echo -e "Closing public network access to storage account $SA_NAME..."

  if ! sa::does_sa_exist "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if sa::is_sa_rg_deleting "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run storage account update --name "$SA_NAME" --public-network-access Enabled --default-action Deny --output none
  echo -e " Public network access closed\n"
}

# Echoes the current perimeter state: open, closed, absent, or unknown.
# Deliberately quiet - callers use this to render status tables.
#
# "unknown" is a distinct answer on purpose. A failed az call is not evidence
# that an account is absent - an expired token or a transient control-plane
# error fails the same way, and az does not reliably distinguish them by exit
# code or message. Reporting either as "absent" would make lock-status read as
# safe while the real state went unread. So absence is confirmed separately with
# a list query, which returns empty for a missing account rather than failing.
function sa::get_state() {
  local SA_NAME="${1:?SA_NAME not set}"

  local SA_JSON
  if SA_JSON=$(az::run --quiet storage account show \
        --name "$SA_NAME" \
        --query "{ publicNetworkAccess: publicNetworkAccess, defaultAction: networkRuleSet.defaultAction }" \
        --output json 2>/dev/null); then

    local PUBLIC_ACCESS DEFAULT_ACTION
    PUBLIC_ACCESS=$(jq -r '.publicNetworkAccess // empty' <<< "$SA_JSON")
    DEFAULT_ACTION=$(jq -r '.defaultAction // empty' <<< "$SA_JSON")

    if [[ "$PUBLIC_ACCESS" == "Disabled" || "$DEFAULT_ACTION" == "Deny" ]]; then
      echo "closed"
    else
      echo "open"
    fi
    return 0
  fi

  local FOUND
  if ! FOUND=$(az::run --quiet storage account list --query "[?name=='${SA_NAME}'].id" --output tsv 2>/dev/null); then
    echo "unknown"
  elif [[ -z "$FOUND" ]]; then
    echo "absent"
  else
    echo "unknown"   # it exists, but its state could not be read
  fi
}


function sa::does_sa_exist() {

  local SA_NAME="$1"

  if [[ -z $(az::run --quiet storage account show --name "$SA_NAME" --query "id" --output tsv 2>/dev/null) ]]; then
    echo -e " Storage account $SA_NAME not found\n"
    return 1
  fi

  return 0
}

function sa::is_sa_rg_deleting() {

  local SA_NAME="$1"

  local SA_RG_NAME
  SA_RG_NAME=$(az::run --quiet storage account show --name "$SA_NAME" --query "resourceGroup" --output tsv)

  if [[ $(az::run --quiet group show --name "${SA_RG_NAME}" --query "properties.provisioningState" --output tsv) == "Deleting" ]]; then
    echo -e " Resource group ${SA_RG_NAME} is being deleted\n"
    return 0
  fi

  return 1
}
