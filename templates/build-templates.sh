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
source "${SCRIPT_DIR}/../common/libraries/templates.sh"


# ── Main ─────────────────────────────────────────────────────────────────────

_ACR_FQDN=""
_TEMPLATE="all"

function main() {
  log::banner "templates/build-templates.sh"

  parse_args "$@"

  [[ "$_TEMPLATE" != "all" ]] && log::h1 "Building template: $_TEMPLATE"

  local TEMPLATE_PATHS
  templates::get_template_paths TEMPLATE_PATHS

  if [[ "$_TEMPLATE" != "all" ]] && [[ " ${TEMPLATE_PATHS[*]} " != *" ${_TEMPLATE} "* ]]; then
    log::error "'$_TEMPLATE' not recognised. Valid values: all ${TEMPLATE_PATHS[*]}"
    exit 1
  fi

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Add container registry network exception"
  acr::add_network_exception "${ACR_NAME}"

  log::h1 "Login to container registry"
  az::acr_login "${ACR_NAME}"

  log::h1 "Determine ACR FQDN"
  _ACR_FQDN=$(az::determine_acr_fqdn "${ACR_NAME}")
  echo "$_ACR_FQDN"

  log::h1 "Derive base template image tag"
  local BASE_TEMPLATE_PATH
  BASE_TEMPLATE_PATH=$(templates::get_base_template_path)

  local BASE_IMAGE_TAG
  BASE_IMAGE_TAG=$(construct_image_tag "${SCRIPT_DIR}/${BASE_TEMPLATE_PATH}")
  log::body "${BASE_IMAGE_TAG}"

  log::h1 "Build base template"
  if [[ "$_TEMPLATE" == "all" || "$_TEMPLATE" == "$BASE_TEMPLATE_PATH" ]]; then
    build_template "${SCRIPT_DIR}/${BASE_TEMPLATE_PATH}"
  fi

  log::h1 "Build templates"

  local TEMPLATE_PATH
  for TEMPLATE_PATH in "${TEMPLATE_PATHS[@]}"; do

    if [[ "$_TEMPLATE" != "all" && "$_TEMPLATE" != "$TEMPLATE_PATH" ]]; then
      continue
    fi

    log::h2 "Build template $TEMPLATE_PATH"
    build_template "${SCRIPT_DIR}/${TEMPLATE_PATH}" "$BASE_IMAGE_TAG"
  done
}

function parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --template) shift; _TEMPLATE="${1:?--template requires a value}" ;;
      *) log::error "Unexpected argument: '$1'"; exit 1 ;;
    esac
    shift
  done
}

function build_template() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"
  local BASE_IMAGE_TAG="${2:-}"

  local IMAGE_TAG
  IMAGE_TAG=$(construct_image_tag "$TEMPLATE_DIR")

  build_image "$IMAGE_TAG" "$TEMPLATE_DIR" "$BASE_IMAGE_TAG"
  docker::push_image "$IMAGE_TAG"
}

function construct_image_tag() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"

  local IMAGE_NAME
  local IMAGE_VERSION
  IMAGE_NAME=$(templates::get_template_name "${TEMPLATE_DIR}")
  IMAGE_VERSION=$(templates::get_template_version "${TEMPLATE_DIR}")

  docker::get_template_image_tag "$_ACR_FQDN" "$IMAGE_NAME" "$IMAGE_VERSION"
}

function build_image() {
  local TAG="${1:?TAG not set}"
  local CONTEXT="${2:?CONTEXT not set}"
  local BASE_IMAGE_TAG="${3:-}"

  local BUILD_ARG_FLAG=()

  if [[ -n "${BASE_IMAGE_TAG}" ]]; then
    BUILD_ARG_FLAG=(
      "BASE_IMAGE=${BASE_IMAGE_TAG%:*}"
      "BASE_IMAGE_VER=${BASE_IMAGE_TAG#*:}"
    )
  fi

  docker::build_image "$TAG" "$CONTEXT" "${BUILD_ARG_FLAG[@]}"
}

main "$@"
