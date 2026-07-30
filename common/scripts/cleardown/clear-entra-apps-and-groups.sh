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

APP_NAMES=(
  "$TRE_ID API"
  "$TRE_ID Application Admin"
  "$TRE_ID Automation Admin"
  "$TRE_ID UX"
  "sp-${TRE_ID}-github-dev"
)

WS_APP_NAME_PREFIX="${TRE_ID}-ws-"

GROUP_NAMES=(
  "sg-${TRE_ID}-postgres-admins"
)

COMMANDS=()

function main() {

  echo "Finding app registrations..."

  local app_name
  for app_name in "${APP_NAMES[@]}"; do
    local app_id
    app_id=$(az ad app list --display-name "$app_name" --query [].id --output tsv)

    if [[ -n $app_id ]]; then
      COMMANDS+=("az ad app delete --id \"$app_id\"  # $app_name")
    fi
  done

  echo "Finding workspace app registrations..."

  local ws_app_names
  ws_app_names=$(az ad app list --all --query "[?starts_with(displayName, '$WS_APP_NAME_PREFIX')].displayName" --output tsv | sort)

  for ws_app_name in $ws_app_names; do
    local ws_app_id
    ws_app_id=$(az ad app list --display-name "$ws_app_name" --query [].id --output tsv)

    if [[ -n $ws_app_id ]]; then
      COMMANDS+=("az ad app delete --id \"$ws_app_id\"  # $ws_app_name")
    fi
  done

  echo "Finding groups..."

  local group_name
  for group_name in "${GROUP_NAMES[@]}"; do
    local group_id
    group_id=$(az ad group list --display-name "$group_name" --query [].id --output tsv)

    if [[ -n $group_id ]]; then
      COMMANDS+=("az ad group delete --group \"$group_name\"  # $group_name")
    fi
  done

  echo -e "To remove entra apps and groups, please run:"
  for cmd in "${COMMANDS[@]}"; do
    echo "$cmd"
  done

}

main
