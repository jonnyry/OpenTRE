#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-sa-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/npm.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"

main() {

  log::banner "ui/build-ui.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Add storage account network exception"
  sa::add_network_exception "$WEB_STORAGE_ACCOUNT_NAME"

  local WEB_STORAGE_CONTAINER_NAME
  WEB_STORAGE_CONTAINER_NAME=$(opentre::get_web_storage_container_name)

  cd "${SCRIPT_DIR}/app"

  log::h1 "Creating UI config"
  create_ui_config

  log::h1 "Install UI packages"
  npm::run install

  log::h1 "Build UI"
  npm::run run build

  log::h1 "Upload UI to static web storage account '$WEB_STORAGE_ACCOUNT_NAME'"

  local CONTENT_DIR="${SCRIPT_DIR}/app/dist"

  # shellcheck disable=SC2016
  az storage blob upload-batch \
      --account-name "${WEB_STORAGE_ACCOUNT_NAME}" \
      --auth-mode login \
      --destination "${WEB_STORAGE_CONTAINER_NAME}" \
      --source "${CONTENT_DIR}" \
      --no-progress \
      --only-show-errors \
      --overwrite

  log::h1 "Done"
}

function create_ui_config() {

  local UI_VERSION
  UI_VERSION=$(jq -r '.version' package.json)

  local ACTIVE_DIRECTORY_URI="https://login.microsoftonline.com"
  local TRE_URL="/api"

  jq --arg rootClientId "${UI_CLIENT_ID}" \
  --arg rootTenantId "${AZURE_TENANT_ID}" \
  --arg treApplicationId "api://${API_CLIENT_ID}" \
  --arg treUrl "${TRE_URL}" \
  --arg treId "${OPENTREID}" \
  --arg version "${UI_VERSION}" \
  --arg activeDirectoryUri "${ACTIVE_DIRECTORY_URI}" \
  --argjson userManagementEnabled "${USER_MANAGEMENT_ENABLED:-false}" \
  --arg uiSiteName "${UI_SITE_NAME:-}" \
  --arg uiFooterText "${UI_FOOTER_TEXT:-}" \
  --argjson costReportingEnabled "${COST_REPORTING_ENABLED:-true}" \
  '. + $ARGS.named' ./src/config.source.json > ./src/config.json

}

main
