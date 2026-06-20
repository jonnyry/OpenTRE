#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Storage Account firewall IP exception management.
#
# Provides sa::add_ip_exception <storage-account-name>, which adds the
# current machine's IP to the Storage Account firewall and registers an
# EXIT trap to remove it when the calling script exits.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

sa::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(sa::get_script_dir)/bash.sh"
source "$(sa::get_script_dir)/log.sh"


function sa::add_ip_exception() {
  local SA_NAME="${1:?SA_NAME not set}"
  
  bash::add_exit_trap "sa::remove_network_exception '$SA_NAME'"
  sa::add_network_exception "$SA_NAME"
}

function sa::add_network_exception() {
  local SA_NAME="${1:?Storage account name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Adding deployment network exception to storage account $SA_NAME..."

  if ! sa::does_sa_exist "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

#  az::run storage account network-rule add --account-name "$SA_NAME" --ip-address "$MY_IP" --output none
  az::run storage account update --name "$SA_NAME" --public-network-access Enabled --default-action Allow --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=10

  while true; do

    local SA_OUTPUT

    if SA_OUTPUT=$(az::run storage container list --account-name "$SA_NAME" --auth-mode login --query '[].name' --output tsv 2>&1); then
      echo -e " Storage account $SA_NAME is now accessible"
      break
    fi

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
  local SA_NAME="${1:?Storage account name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Remove deployment network exception from storage account $SA_NAME..."

  if ! sa::does_sa_exist "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if sa::is_sa_rg_deleting "$SA_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

#  az::run storage account network-rule remove --account-name "$SA_NAME" --ip-address "$MY_IP" --output none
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
