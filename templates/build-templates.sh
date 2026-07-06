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

_ACR_FQDN=""
_REPO_ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
_TEMPLATES_YAML="${SCRIPT_DIR}/templates.yaml"
_TEMPLATE_YAML="template.yaml"

function main() {
  log::banner "templates/build-templates.sh"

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

  log::h1 "Build base template"
  local BASE_TEMPLATE_PATH
  local BASE_IMAGE_TAG

  BASE_TEMPLATE_PATH=$(yq -r '.templates.base-template' "${_TEMPLATES_YAML}")
  BASE_IMAGE_TAG=$(construct_image_tag "${_REPO_ROOT_DIR}/${BASE_TEMPLATE_PATH}")
  build_template "${_REPO_ROOT_DIR}/${BASE_TEMPLATE_PATH}"

  log::h1 "Build templates"
  local TEMPLATE_PATHS
  mapfile -t TEMPLATE_PATHS < <(yq -r '.templates.workspaces[], .templates.workspace-services[], .templates.shared-services[]' "${_TEMPLATES_YAML}")

  local TEMPLATE_PATH
  for TEMPLATE_PATH in "${TEMPLATE_PATHS[@]}"; do

    log::h2 "Build template $TEMPLATE_PATH"

    if [[ ! -f "${_REPO_ROOT_DIR}/${TEMPLATE_PATH}/${_TEMPLATE_YAML}" ]]; then
      log::error "Template not found: ${_REPO_ROOT_DIR}/${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
      exit 1
    fi

    build_template "${_REPO_ROOT_DIR}/${TEMPLATE_PATH}" "$BASE_IMAGE_TAG"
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
  IMAGE_NAME=$(yq -r '.name' "${TEMPLATE_DIR}/${_TEMPLATE_YAML}")
  IMAGE_VERSION=$(yq -r '.version' "${TEMPLATE_DIR}/${_TEMPLATE_YAML}")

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


main
