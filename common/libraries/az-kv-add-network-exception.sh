#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Key Vault firewall management
#
# Provides kv::add_network_exception <kv-name>, which opens the KV
# network firewall and registers an EXIT trap to close it when the
# calling script exits.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

function kv::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(kv::get_script_dir)/az.sh"
source "$(kv::get_script_dir)/bash.sh"
source "$(kv::get_script_dir)/log.sh"


function kv::add_network_exception() {
  local KV_NAME="${1:?KV_NAME not set}"

  bash::add_exit_trap "kv::remove_network_exception '$KV_NAME'"

  echo -e "Adding deployment network exception to key vault $KV_NAME..."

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
      echo -e "Could not add deployment network exception for $KV_NAME"
      echo -e "Unable to access key vault $KV_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$KV_OUTPUT\n"

      exit 1
    fi

    echo " Unable to access key vault $KV_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function kv::remove_network_exception() {
  local KV_NAME="${1:?KV_NAME required}"

  echo -e "Removing deployment network exception from key vault $KV_NAME..."

  if ! kv::does_kv_exist "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if kv::is_kv_rg_deleting "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run keyvault update --name "$KV_NAME" --public-network-access Enabled --default-action Deny --output none
  echo -e " Deployment network exception removed\n"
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
