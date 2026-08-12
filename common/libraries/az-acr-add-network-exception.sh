#!/bin/bash

# ---------------------------------------------------------------------------
# Library: ACR firewall management
#
# Provides three levels of control:
#
#   acr::add_network_exception <acr-name> - open, and register an EXIT trap to
#                                           close again when the calling script
#                                           exits - but only if it was closed to
#                                           begin with. A registry that was
#                                           already open is left open, so an
#                                           explicit unlock survives the script.
#   acr::open  <acr-name>                 - open, no trap. The caller owns
#                                           closing it. Use when the window
#                                           spans more than one script.
#   acr::close <acr-name>                 - close.
#   acr::get_state <acr-name>             - echo open | closed | absent.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

function acr::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(acr::get_script_dir)/az.sh"
source "$(acr::get_script_dir)/bash.sh"
source "$(acr::get_script_dir)/log.sh"


function acr::add_network_exception() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  local STATE
  STATE=$(acr::get_state "$ACR_NAME")

  # Refuse to guess. If the state could not be read we cannot tell whether we
  # would be closing something an explicit unlock deliberately left open.
  if [[ "$STATE" == "unknown" ]]; then
    log::error "Could not determine the network state of ACR $ACR_NAME - refusing to continue."
    return 1
  fi

  # Only take responsibility for closing if we are the one opening it. A
  # registry that is already open was opened deliberately - by an explicit
  # unlock, or by another script in the same operation - so leave it as we found
  # it. Without this, any script closes the perimeter on exit and an explicit
  # unlock cannot span more than one script.
  if [[ "$STATE" == "open" ]]; then
    echo -e "ACR $ACR_NAME was already open - leaving it open"
  else
    bash::add_exit_trap "acr::remove_network_exception '$ACR_NAME'"
  fi

  # Always run, even when already open: it confirms reachability from this
  # machine rather than assuming it.
  acr::open "$ACR_NAME"
}

function acr::open() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  # Already open means already reachable, and the poll below is the expensive
  # part - there is nothing left to wait for. Without this every script that
  # opens the perimeter re-polls what an earlier unlock already confirmed.
  if [[ "$(acr::get_state "$ACR_NAME")" == "open" ]]; then
    echo -e "ACR $ACR_NAME is already open"
    return 0
  fi

  echo -e "Opening public network access to ACR $ACR_NAME..."

  if ! acr::does_acr_exist "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run acr update --name "$ACR_NAME" --public-network-enabled "true" --default-action Allow --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=10

  while true; do

    local ACR_OUTPUT

    if ACR_OUTPUT=$(az::run acr repository list --name "$ACR_NAME" --output tsv 2>&1); then
      echo -e " ACR $ACR_NAME is now accessible"
      break
    fi

    if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
      log::error "Could not open ACR $ACR_NAME"
      echo -e "Unable to access ACR $ACR_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$ACR_OUTPUT\n"

      # return, not exit: callers opening several resources need to attempt them
      # all and report at the end rather than dying part way through.
      return 1
    fi

    echo " Unable to access ACR $ACR_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function acr::remove_network_exception() {
  acr::close "$@"
}

function acr::close() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  echo -e "Closing public network access to ACR $ACR_NAME..."

  if ! acr::does_acr_exist "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if acr::is_acr_rg_deleting "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run acr update --name "$ACR_NAME" --public-network-enabled "true" --default-action Deny --output none
  echo -e " Public network access closed\n"
}

# Echoes the current perimeter state: open, closed, absent, or unknown.
# Deliberately quiet - callers use this to render status tables.
#
# networkRuleSet is only present on Premium SKU registries, so a null
# defaultAction on a registry that exists means "unrestricted", not "absent".
#
# "unknown" is a distinct answer on purpose. A failed az call is not evidence
# that a registry is absent - an expired token or a transient control-plane
# error fails the same way, and az does not reliably distinguish them by exit
# code or message. Reporting either as "absent" would make lock-status read as
# safe while the real state went unread. So absence is confirmed separately with
# a list query, which returns empty for a missing registry rather than failing.
function acr::get_state() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  local ACR_JSON
  if ACR_JSON=$(az::run --quiet acr show \
        --name "$ACR_NAME" \
        --query "{ publicNetworkAccess: publicNetworkAccess, defaultAction: networkRuleSet.defaultAction }" \
        --output json 2>/dev/null); then

    local PUBLIC_ACCESS DEFAULT_ACTION
    PUBLIC_ACCESS=$(jq -r '.publicNetworkAccess // empty' <<< "$ACR_JSON")
    DEFAULT_ACTION=$(jq -r '.defaultAction // empty' <<< "$ACR_JSON")

    if [[ "$PUBLIC_ACCESS" == "Disabled" || "$DEFAULT_ACTION" == "Deny" ]]; then
      echo "closed"
    else
      echo "open"
    fi
    return 0
  fi

  local FOUND
  if ! FOUND=$(az::run --quiet acr list --query "[?name=='${ACR_NAME}'].id" --output tsv 2>/dev/null); then
    echo "unknown"
  elif [[ -z "$FOUND" ]]; then
    echo "absent"
  else
    echo "unknown"   # it exists, but its state could not be read
  fi
}

function acr::does_acr_exist() {

  local ACR_NAME="$1"

  if [[ -z $(az::run --quiet acr show --name "$ACR_NAME" --query "id" --output tsv 2>/dev/null) ]]; then
    echo -e " ACR $ACR_NAME not found\n"
    return 1
  fi

  return 0
}

function acr::is_acr_rg_deleting() {

  local ACR_NAME="$1"

  local ACR_RG_NAME
  ACR_RG_NAME=$(az::run --quiet acr show --name "$ACR_NAME" --query "resourceGroup" --output tsv)

  if [[ $(az::run --quiet group show --name "${ACR_RG_NAME}" --query "properties.provisioningState" --output tsv) == "Deleting" ]]; then
    echo -e " Resource group ${ACR_RG_NAME} is being deleted\n"
    return 0
  fi

  return 1
}
