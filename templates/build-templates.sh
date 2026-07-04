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

source "${SCRIPT_DIR}/templates.env"

# ── Main ─────────────────────────────────────────────────────────────────────

_ACR_FQDN=""

main() {
  log::banner "templates/build-templates.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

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

  local BASE_IMAGE_TAG
  local BASE_TEMPLATE_DIR="$TEMPLATE_ROOT_DIR/$BASE_TEMPLATE"
  BASE_IMAGE_TAG=$(construct_and_validate_image_tag "$BASE_TEMPLATE_DIR")
  build_base_template "$BASE_TEMPLATE_DIR" "$BASE_IMAGE_TAG"

  log::h1 "Build workspace templates"

  if [[ ${#WORKSPACE_TEMPLATES[@]} -eq 0 ]]; then
    log::body "No workspace templates found"
  fi

  local TEMPLATE
  for TEMPLATE in "${WORKSPACE_TEMPLATES[@]}"; do
    build_template "$TEMPLATE_ROOT_DIR/$TEMPLATE" "$BASE_IMAGE_TAG"
  done

  log::h1 "Build workspace service templates"

  if [[ ${#WORKSPACE_SERVICE_TEMPLATES[@]} -eq 0 ]]; then
    log::body "No workspace service templates found"
  fi

  for TEMPLATE in "${WORKSPACE_SERVICE_TEMPLATES[@]}"; do
    build_template "$TEMPLATE_ROOT_DIR/$TEMPLATE" "$BASE_IMAGE_TAG"
  done

  log::h1 "Build shared service templates"

  if [[ ${#SHARED_SERVICE_TEMPLATES[@]} -eq 0 ]]; then
    log::body "No shared service templates found"
  fi

  for TEMPLATE in "${SHARED_SERVICE_TEMPLATES[@]}"; do
    build_template "$TEMPLATE_ROOT_DIR/$TEMPLATE" "$BASE_IMAGE_TAG"
  done
}

build_base_template() {
  local BASE_TEMPLATE_DIR="${1:?BASE_TEMPLATE_DIR not set}"
  local BASE_IMAGE_TAG="${2:?BASE_IMAGE_TAG not set}"

  log::h2 "Build base template image $BASE_IMAGE_TAG"
  build_image "$BASE_IMAGE_TAG" "$BASE_TEMPLATE_DIR"

  log::h2 "Push base template image $BASE_IMAGE_TAG"
  push_image "$BASE_IMAGE_TAG"
}

build_template() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"
  local BASE_IMAGE_TAG="${2:?BASE_IMAGE_TAG not set}"

  local IMAGE_TAG
  IMAGE_TAG=$(construct_and_validate_image_tag "$TEMPLATE_DIR")

  log::h2 "Build template image $IMAGE_TAG"
  build_image "$IMAGE_TAG" "$TEMPLATE_DIR" "$BASE_IMAGE_TAG"

  log::h2 "Push template image $IMAGE_TAG"
  push_image "$IMAGE_TAG"
}

construct_and_validate_image_tag() {
  local TEMPLATE_DIR="${1:?TEMPLATE_DIR not set}"
  local TEMPLATE_YAML="template.yaml"
  local ACR_FQDN="$_ACR_FQDN"

  local IMAGE_NAME
  local IMAGE_VERSION
  IMAGE_NAME=$(yq -r '.name' "${TEMPLATE_DIR}/${TEMPLATE_YAML}")
  IMAGE_VERSION=$(yq -r '.version' "${TEMPLATE_DIR}/${TEMPLATE_YAML}")

  if [[ "$TEMPLATE_DIR" != *"$IMAGE_NAME" ]]; then
    log::error "\nERROR: Image name '$IMAGE_NAME' does not match template directory '$TEMPLATE_DIR'" >&2
    exit 1
  fi

  echo "${ACR_FQDN}/opentre/templates/${IMAGE_NAME}:${IMAGE_VERSION}"
}


build_image() {
  local TAG="${1:?TAG not set}"
  local CONTEXT="${2:?CONTEXT not set}"
  local BASE_IMAGE_TAG="${3:-}"

  local BUILD_ARG_FLAG=()

  if [[ -n "${BASE_IMAGE_TAG}" ]]; then
    BUILD_ARG_FLAG=(
      --build-arg "BASE_IMAGE=${BASE_IMAGE_TAG%:*}"
      --build-arg "BASE_IMAGE_VER=${BASE_IMAGE_TAG#*:}"
    )
  fi

  docker::run build \
    --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom \
    --build-arg BUILDKIT_INLINE_CACHE=1 \
    "${BUILD_ARG_FLAG[@]}" \
    --tag "${TAG}" \
    "${CONTEXT}"
}

push_image() {
  local TAG="${1:?TAG not set}"

  local ATTEMPT=1
  local MAX_ATTEMPTS=5

  while true; do
    if docker::run push "${TAG}"; then
      return 0
    fi

    if [[ "${ATTEMPT}" -eq "${MAX_ATTEMPTS}" ]]; then
      log::error "Failed to push ${TAG} after ${ATTEMPT}/${MAX_ATTEMPTS} attempts"
      exit 1
    fi

    log::body "Push failed for ${TAG} (attempt ${ATTEMPT}/${MAX_ATTEMPTS}). Retrying in 10s..."
    sleep 10
    ((ATTEMPT++))
  done
}

main
