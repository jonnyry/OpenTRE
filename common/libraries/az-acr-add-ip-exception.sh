#!/bin/bash

# ---------------------------------------------------------------------------
# Library: ACR firewall IP exception management.
#
# Provides acr::add_ip_exception <acr-name>, which adds the
# current machine's IP to the ACR firewall and registers an
# EXIT trap to remove it when the calling script exits.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

acr::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(acr::get_script_dir)/bash.sh"
source "$(acr::get_script_dir)/log.sh"


function acr::add_ip_exception() {
  local ACR_NAME="${1:?ACR name required}"

  bash::add_exit_trap "acr::remove_network_exception '$ACR_NAME'"
  acr::add_network_exception "$ACR_NAME"
}

function acr::add_network_exception() {
  local ACR_NAME="${1:?ACR name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Adding deployment network exception to ACR $ACR_NAME..."

  if ! acr::does_acr_exist "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if ! acr::has_network_rule "$ACR_NAME" "$MY_IP"; then
    az::run acr network-rule add --name "$ACR_NAME" --ip-address "$MY_IP" --output none
  else
    echo -e " IP $MY_IP already in ACR network rules, skipping add"
  fi
  az::run acr update --name "$ACR_NAME" --public-network-enabled "true" --default-action Deny --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=10

  while true; do

    local ACR_OUTPUT

    if ACR_OUTPUT=$(az::run acr repository list --name "$ACR_NAME" --output tsv 2>&1); then
      echo -e " ACR $ACR_NAME is now accessible"
      break
    fi

    if [ $ATTEMPT -eq $MAX_ATTEMPTS ]; then
      echo -e "Could not add deployment network exception for $ACR_NAME"
      echo -e "Unable to access ACR $ACR_NAME after $ATTEMPT/$MAX_ATTEMPTS.\n"
      echo -e "$ACR_OUTPUT\n"

      exit 1
    fi

    echo " Unable to access ACR $ACR_NAME after $ATTEMPT/$MAX_ATTEMPTS. Waiting for network rules to take effect."
    sleep 5
    ((ATTEMPT++))

  done

}

function acr::remove_network_exception() {
  local ACR_NAME="${1:?ACR name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Removing deployment network exception from ACR $ACR_NAME..."

  if ! acr::does_acr_exist "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if acr::is_acr_rg_deleting "$ACR_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run acr network-rule remove --name "$ACR_NAME" --ip-address "$MY_IP" --output none
  echo -e " Deployment network exception removed\n"
}


function acr::has_network_rule() {
  
  local ACR_NAME="${1:?ACR name required}"
  local IP="${2:?IP required}"

  az::run --quiet acr network-rule list --name "$ACR_NAME" --query "ipRules[].ipAddressOrRange" --output tsv 2>/dev/null \
    | grep -qF "$IP"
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
