#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-acr-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/docker.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/templates.sh"

_ACR_FQDN=""
_TEMPLATE="all"

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {
  log::banner "templates/build-templates.sh"

  parse_args "$@"

  [[ "$_TEMPLATE" != "all" ]] && log::h1 "Building template: $_TEMPLATE"

  local TEMPLATE_PATHS
  templates::get_template_paths TEMPLATE_PATHS

  if [[ "$_TEMPLATE" != "all" ]] && ! templates::is_valid_template_path "$_TEMPLATE"; then
    log::error "'$_TEMPLATE' not recognised. Valid values: all ${TEMPLATE_PATHS[*]}"
    exit 1
  fi

  log::h1 "Loading manifest"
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

  if [[ "$_TEMPLATE" == "all" ]]; then
    log::h1 "Build base template"
    build_template "${SCRIPT_DIR}/${BASE_TEMPLATE_PATH}"
  fi

  log::h1 "Build templates"

  local TEMPLATE_PATH
  for TEMPLATE_PATH in "${TEMPLATE_PATHS[@]}"; do

    if [[ "$_TEMPLATE" != "all" && "$_TEMPLATE" != "$TEMPLATE_PATH" ]]; then
      continue
    fi

    local RUNTIME_IMAGE_NAME
    RUNTIME_IMAGE_NAME=$(templates::get_runtime_image_name "${SCRIPT_DIR}/${TEMPLATE_PATH}")

    if [[ -n "${RUNTIME_IMAGE_NAME}" ]]; then
      if templates::does_runtime_image_require_import "${SCRIPT_DIR}/${TEMPLATE_PATH}"; then
        log::h1 "Import runtime image ${RUNTIME_IMAGE_NAME} for template $TEMPLATE_PATH"
        import_runtime_image "${SCRIPT_DIR}/${TEMPLATE_PATH}"
      else
        log::h1 "Build runtime image ${RUNTIME_IMAGE_NAME} for template $TEMPLATE_PATH"
        build_runtime_image "${SCRIPT_DIR}/${TEMPLATE_PATH}"
      fi
    fi

    log::h1 "Build template $TEMPLATE_PATH"
    build_template "${SCRIPT_DIR}/${TEMPLATE_PATH}" "$BASE_IMAGE_TAG"
  done

  log::h1 "Done"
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

function import_runtime_image() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"

  local IMAGE_NAME
  local IMPORT_SOURCE
  local IMPORT_TAG

  IMAGE_NAME=$(templates::get_runtime_image_name "${TEMPLATE_DIR}")
  IMPORT_SOURCE=$(templates::get_runtime_image_import_source "${TEMPLATE_DIR}")
  IMPORT_TAG=$(templates::get_runtime_image_import_tag "${TEMPLATE_DIR}")

  echo "Importing ${IMPORT_SOURCE}:${IMPORT_TAG} to ACR as ${IMAGE_NAME}:${IMPORT_TAG}..."
  az::run acr import \
    --name "${ACR_NAME}" \
    --source "${IMPORT_SOURCE}:${IMPORT_TAG}" \
    --image "${IMAGE_NAME}:${IMPORT_TAG}" \
    --force

  echo "Image imported successfully"
}

function build_runtime_image() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"

  local IMAGE_NAME
  local DOCKERFILE
  local CONTEXT
  local VERSION_FILE

  IMAGE_NAME=$(templates::get_runtime_image_name "${TEMPLATE_DIR}")
  DOCKERFILE=$(templates::get_runtime_image_dockerfile "${TEMPLATE_DIR}")
  CONTEXT=$(templates::get_runtime_image_context "${TEMPLATE_DIR}")
  VERSION_FILE=$(templates::get_runtime_image_version_file "${TEMPLATE_DIR}")

  VERSION=$(sed -n 's/__version__ = "\(.*\)"/\1/p' "${TEMPLATE_DIR}/${VERSION_FILE}")

  local IMAGE_TAG
  IMAGE_TAG=$(docker::get_runtime_image_tag "$_ACR_FQDN" "$IMAGE_NAME" "$VERSION")

  docker::build_image "$IMAGE_TAG" "${TEMPLATE_DIR}/${CONTEXT}" "--file" "${TEMPLATE_DIR}/${DOCKERFILE}"
  docker::push_image "$IMAGE_TAG"
}

function build_template() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"
  local BASE_IMAGE_TAG="${2:-}"

  local IMAGE_TAG
  IMAGE_TAG=$(construct_image_tag "$TEMPLATE_DIR")

  local EXTRA_FLAGS=()

  if [[ -n "${BASE_IMAGE_TAG}" ]]; then
    EXTRA_FLAGS+=(
      "--build-arg" "BASE_IMAGE=${BASE_IMAGE_TAG%:*}"
      "--build-arg" "BASE_IMAGE_VER=${BASE_IMAGE_TAG#*:}"
    )
  fi

  local ADDITIONAL_CONTEXT
  ADDITIONAL_CONTEXT=$(templates::get_docker_additional_context "$TEMPLATE_DIR")

  if [[ -n "${ADDITIONAL_CONTEXT}" ]]; then
    EXTRA_FLAGS+=("--build-context" "${ADDITIONAL_CONTEXT}")
  fi

  docker::build_image "$IMAGE_TAG" "$TEMPLATE_DIR" "${EXTRA_FLAGS[@]}"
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

main "$@"
