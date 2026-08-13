#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Storage Account firewall management
#
# Provides sa::add_network_exception <sa-name>, which opens the SA
# network firewall and registers an EXIT trap to close it when the
# calling script exits.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

function sa::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(sa::get_script_dir)/bash.sh"
source "$(sa::get_script_dir)/log.sh"


function sa::add_network_exception() {
  local SA_NAME="${1:?SA_NAME not set}"

  bash::add_exit_trap "sa::remove_network_exception '$SA_NAME'"

  echo -e "Adding deployment network exception to storage account $SA_NAME..."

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
      echo -e "Could not add deployment network exception for $SA_NAME"
      echo -e "Unable to access storage account $SA_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$SA_OUTPUT\n"

      exit 1
    fi

    echo " Unable to access storage account $SA_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function sa::remove_network_exception() {
  local SA_NAME="${1:?SA_NAME not set}"

  echo -e "Remove deployment network exception from storage account $SA_NAME..."

  if ! sa::does_sa_exist "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if sa::is_sa_rg_deleting "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run storage account update --name "$SA_NAME" --public-network-access Enabled --default-action Deny --output none
  echo -e " Deployment network exception removed\n"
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
