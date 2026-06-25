#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/npm.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"


main() {

  log::banner "ui/build-ui.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  cd "${SCRIPT_DIR}/app"

  log::h1 "Creating UI config"

  UI_VERSION=$(jq -r '.version' package.json)
  ACTIVE_DIRECTORY_URI="https://login.microsoftonline.com"
  TRE_URL="/api"

  jq --arg rootClientId "${UI_CLIENT_ID}" \
  --arg rootTenantId "${AZURE_TENANT_ID}" \
  --arg treApplicationId "api://${API_CLIENT_ID}" \
  --arg treUrl "${TRE_URL}" \
  --arg treId "${OPENTREID}" \
  --arg version "${UI_VERSION}" \
  --arg activeDirectoryUri "${ACTIVE_DIRECTORY_URI}" \
  --arg userManagementEnabled "${USER_MANAGEMENT_ENABLED:-False}" \
  --arg uiSiteName "${UI_SITE_NAME:-}" \
  --arg uiFooterText "${UI_FOOTER_TEXT:-}" \
  '. + $ARGS.named' ./src/config.source.json > ./src/config.json

  log::h1 "Install UI packages"
  npm::run install

  log::h1 "Build UI"
  npm::run run build

  # popd

  # CONTENT_DIR="$DIR/../../ui/app/dist" "$DIR/upload_static_web.sh"
}


main