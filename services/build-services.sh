#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-acr-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/docker.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

readonly SERVICES=("airlock-processor" "api" "resource-processor")

main() {
  local SERVICE="${1:-all}"

  if [[ "$SERVICE" != "all" ]] && [[ " ${SERVICES[*]} " != *" $SERVICE "* ]]; then
    log::error "'$SERVICE' not recognised. Valid values: all ${SERVICES[*]}"
    exit 1
  fi

  log::banner "services/build-services.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Add container registry network exception"
  acr::add_network_exception "${ACR_NAME}"

  log::h1 "Login to container registry"
  az::acr_login "${ACR_NAME}"

  log::h1 "Determine ACR FQDN"
  local ACR_FQDN
  ACR_FQDN=$(az::determine_acr_fqdn "${ACR_NAME}")
  echo "$ACR_FQDN"

  if [[ "$SERVICE" == "all" || "$SERVICE" == "airlock-processor" ]]; then
    log::h1 "Build airlock-processor"
    build_and_push_service_image "airlock-processor" "$ACR_FQDN"
  fi

  if [[ "$SERVICE" == "all" || "$SERVICE" == "api" ]]; then
    log::h1 "Build api"
    build_and_push_service_image "api" "$ACR_FQDN"
  fi

  if [[ "$SERVICE" == "all" || "$SERVICE" == "resource-processor" ]]; then
    log::h1 "Build resource-processor"
    build_and_push_service_image "resource-processor" "$ACR_FQDN"
  fi
}

function build_and_push_service_image() {
  local SERVICE="${1:?SERVICE not set}"
  local ACR_FQDN="${2:?ACR_FQDN not set}"

  SERVICE_DIRECTORY="$SCRIPT_DIR/$SERVICE"

  local VERSION
  VERSION=$(get_service_version_number "$SERVICE_DIRECTORY")

  local IMAGE_TAG
  IMAGE_TAG=$(docker::get_service_image_tag "$ACR_FQDN" "$SERVICE" "$VERSION")

  docker::build_image "$IMAGE_TAG" "$SERVICE_DIRECTORY"
  docker::push_image "$IMAGE_TAG"
}

function get_service_version_number() {
  local DIRECTORY="${1:?DIRECTORY not set}"

  local VERSION_FILE="$DIRECTORY/_version.py"
  sed -n 's/__version__ = "\(.*\)"/\1/p' "$VERSION_FILE"
}

main "$@"
