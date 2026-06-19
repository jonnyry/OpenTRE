#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-acr-add-ip-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/docker.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

readonly TEMPLATES_ROOT_DIR="${SCRIPT_DIR}"
readonly BASE_TEMPLATE_DIR="${TEMPLATES_ROOT_DIR}/base-template"

main() {
  log::banner "templates/build-templates.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Add container registry deployment IP exception"
  acr::add_ip_exception "${ACR_NAME}"

  log::h1 "Login to container registry"
  az::run acr login -n "${ACR_NAME}"

  log::h1 "Determine ACR FQDN"
  local ACR_FQDN
  ACR_FQDN=$(determine_acr_fqdn)
  log::body "ACR_FQDN=$ACR_FQDN"

  log::h1 "Build base template"
  local BASE_IMAGE_TAG
  BASE_IMAGE_TAG=$(construct_image_tag "$ACR_FQDN" "$BASE_TEMPLATE_DIR")
  build_base_template "$BASE_IMAGE_TAG" 

  log::h1 "Build workspace templates"
  build_template "$ACR_FQDN" "$TEMPLATES_ROOT_DIR/workspaces/base" "$BASE_IMAGE_TAG"
}

determine_acr_fqdn() {
  local ACR_DOMAIN_SUFFIX
  ACR_DOMAIN_SUFFIX=$(az::run cloud show --query suffixes.acrLoginServerEndpoint --output tsv)
  echo "${ACR_NAME,,}${ACR_DOMAIN_SUFFIX}"
}

build_template() {
  local ACR_FQDN="${1:?ACR_FQDN not set}"
  local TEMPLATE_DIR="${2:?TEMPLATE_DIR not set}"
  local BASE_IMAGE_TAG="${3:?BASE_IMAGE_TAG not set}"

  local IMAGE_TAG
  IMAGE_TAG=$(construct_image_tag "$ACR_FQDN" "$TEMPLATE_DIR")

  log::h2 "Build template image $IMAGE_TAG"
  build_image "$IMAGE_TAG" "$TEMPLATE_DIR" "$BASE_IMAGE_TAG"

  log::h2 "Push template image $IMAGE_TAG"
  push_image "$IMAGE_TAG"
}

build_base_template() {
  local BASE_IMAGE_TAG="${1:?BASE_IMAGE_TAG not set}"

  log::h2 "Build base template image $BASE_IMAGE_TAG"
  build_image "$BASE_IMAGE_TAG" "$BASE_TEMPLATE_DIR"

  log::h2 "Push base template image $BASE_IMAGE_TAG"
  push_image "$BASE_IMAGE_TAG"
}

construct_image_tag() {
  local ACR_FQDN="${1:?ACR_FQDN not set}"
  local TEMPLATE_DIR="${2:?TEMPLATE_DIR not set}"
  local TEMPLATE_YAML="template.yaml"

  IMAGE_NAME=$(yq -r '.name' "${TEMPLATE_DIR}/${TEMPLATE_YAML}")
  IMAGE_VERSION=$(yq -r '.version' "${TEMPLATE_DIR}/${TEMPLATE_YAML}")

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

  docker::run push "${TAG}"
}

main