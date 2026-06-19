#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-acr-add-ip-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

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


# myacr.azurecr.io/opentre/api:x.x.x
# myacr.azurecr.io/opentre/resource-processor:x.x.x
# myacr.azurecr.io/opentre/airlock-processor:x.x.x
# myacr.azurecr.io/opentre/template-base:x.x.x
    
    ACR_DOMAIN_SUFFIX=$(az::run cloud show --query suffixes.acrLoginServerEndpoint --output tsv)
    ACR_FQDN="${ACR_NAME,,}${ACR_DOMAIN_SUFFIX}"

    IMAGE_NAME="opentre/template-base"
    IMAGE_VERSION="1.0.0"
    IMAGE_TAG="${ACR_FQDN}/${IMAGE_NAME}:${IMAGE_VERSION}"
    IMAGE_CONTEXT="${SCRIPT_DIR}/template-base/"

    log::h1 "Build image $IMAGE_TAG"
    build_image "$IMAGE_TAG" "$IMAGE_CONTEXT"

    log::h1 "Push image $IMAGE_TAG"
    push_image "$IMAGE_TAG"
}


build_image() {
  local TAG="${1}"
  local CONTEXT="${2}"

  docker build \
    --build-arg BUILDKIT_INLINE_CACHE=1 \
    --tag "${TAG}" \
    "${CONTEXT}"
}

push_image() {
  local TAG="${1}"

  docker push "${TAG}"
}

main