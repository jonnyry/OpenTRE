#!/bin/bash

# ---------------------------------------------------------------------------
# Library: Key Vault firewall IP exception management.
#
# Provides kv::add_ip_exception <keyvault-name>, which adds the
# current machine's IP to the Key Vault firewall and registers an
# EXIT trap to remove it when the calling script exits.
#
# Source this library at the top of your script alongside other libraries.
# ---------------------------------------------------------------------------

kv::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(kv::get_script_dir)/bash.sh"
source "$(kv::get_script_dir)/log.sh"


function kv::add_ip_exception() {
  local KV_NAME="${1:?Key Vault name required}"

  bash::add_exit_trap "kv::remove_network_exception '$KV_NAME'"
  kv::add_network_exception "$KV_NAME"
}

function kv::add_network_exception() {
  local KV_NAME="${1:?Key Vault name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Adding deployment network exception to key vault $KV_NAME..."

  if ! kv::does_kv_exist "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run keyvault network-rule add --name "$KV_NAME" --ip-address "$MY_IP" --output none

  local ATTEMPT=1
  local MAX_ATTEMPTS=10

  while true; do

    local KV_OUTPUT

    if KV_OUTPUT=$(az::run keyvault secret list --vault-name "$KV_NAME" --query '[].name' --output tsv 2>&1); then
      echo -e " Key vault $KV_NAME is now accessible"
      break
    fi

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
  local KV_NAME="${1:?Key Vault name required}"

  local MY_IP
  MY_IP=$(bash::get_my_ip)

  echo -e "Removing deployment network exception from key vault $KV_NAME..."

  if ! kv::does_kv_exist "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  if kv::is_kv_rg_deleting "$KV_NAME"; then
    return 0   # don't cause outer sourced script to fail
  fi

  az::run keyvault network-rule remove --name "$KV_NAME" --ip-address "$MY_IP" --output none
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
