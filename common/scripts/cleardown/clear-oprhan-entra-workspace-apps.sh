#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

TRE_ID="${1:-}"

if [[ -z $TRE_ID ]]; then
  echo "Usage: $0 tre_id"
  echo ""
  exit 1
fi

function main() {
  IFS=$'\n'

  echo ""
  echo "Found tre_id = $TRE_ID, querying..."
  echo ""

  local RG_LIST
  RG_LIST=$(az group list --query "[?starts_with(name, 'rg-$TRE_ID-ws-')&&(!contains(name, '-svc-'))].name" --output tsv | sort)
  echo "$TRE_ID resource groups:"
  for RG in $RG_LIST; do
    echo "$RG"
  done
  echo ""

  local RG_LIST_NORMALISED
  RG_LIST_NORMALISED=$(echo -e "$RG_LIST" | cut -c 4-)

  local APP_LIST
  APP_LIST=$(az ad sp list --all --query "[?starts_with(displayName, '$TRE_ID-ws-')].displayName" --output tsv | sort)
  echo "$TRE_ID enterprise applications:"

  for APP in $APP_LIST; do
    local RESULT
    RESULT=$(is_value_in_list "$APP" "$RG_LIST_NORMALISED")

    echo "$APP (corresponding rg=$RESULT)"
  done

  echo ""

  local APP_REG_LIST
  APP_REG_LIST=$(az ad app list --all --query "[?starts_with(displayName, '$TRE_ID-ws-')].displayName" --output tsv | sort)
  echo "$TRE_ID application registrations:"

  for APP_REG in $APP_REG_LIST; do
    local RESULT
    RESULT=$(is_value_in_list "$APP_REG" "$RG_LIST_NORMALISED")

    echo "$APP_REG (corresponding rg=$RESULT)"
  done

  echo ""
  echo "---------------------------------------------------------------"

  echo "Creating cleardown script..."
  echo ""


  for APP in $APP_LIST; do
    local RESULT
    RESULT=$(is_value_in_list "$APP" "$RG_LIST_NORMALISED")

    if [[ $RESULT == "false" ]]; then
      local APP_ID
      APP_ID=$(az ad sp list --display-name "$APP" --query [].id --output tsv)

      echo "az ad sp delete --id $APP_ID  # Enterprise App=$APP"
    fi
  done

  for APP_REG in $APP_REG_LIST; do
    local RESULT
    RESULT=$(is_value_in_list "$APP_REG" "$RG_LIST_NORMALISED")

    if [[ $RESULT == "false" ]]; then
      local APP_REG_ID
      APP_REG_ID=$(az ad app list --display-name "$APP_REG" --query [].id --output tsv)

      echo "az ad app delete --id $APP_REG_ID  # App Reg=$APP_REG"
    fi
  done
}

function is_value_in_list() {

  local VALUE=$1
  local LIST=$2

  IFS=$'\n'

  local FOUND="false"

  for ITEM in $LIST; do
    if [[ "$ITEM" == "$VALUE" ]]; then
      FOUND="true"
      break
    fi
  done

  echo $FOUND
}

main "$@"
