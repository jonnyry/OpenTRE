#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/cli.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"
source "${SCRIPT_DIR}/../libraries/opentre.sh"
source "${SCRIPT_DIR}/../libraries/templates.sh"

_TEMPLATE="shared-services/firewall"
_TEMPLATES_ROOT="${SCRIPT_DIR}/../../templates"
_FRIENDLY_NAME="Firewall"

function main() {
  log::banner "common/scripts/deploy-firewall-shared-service.sh"

  cli::check_tre_cli_installed

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "OPENTREID" \
    "AZURE_LOCATION" \
    "AUTOMATION_ADMIN_CLIENT_ID" \
    "AUTOMATION_ADMIN_CLIENT_SECRET"


  log::h1 "Logging in to TRE CLI"
  local BASE_URL
  BASE_URL=$(opentre::determine_tre_url "${OPENTREID}" "${AZURE_LOCATION}")
  cli::log_in_tre_cli "${BASE_URL}" "${AUTOMATION_ADMIN_CLIENT_ID}" "${AUTOMATION_ADMIN_CLIENT_SECRET}"

  local TEMPLATE_NAME
  local TEMPLATE_VERSION
  TEMPLATE_NAME=$(templates::get_template_name "${_TEMPLATES_ROOT}/${_TEMPLATE}")
  TEMPLATE_VERSION=$(templates::get_template_version "${_TEMPLATES_ROOT}/${_TEMPLATE}")

  log::h1 "Determining current state of shared service ${TEMPLATE_NAME}"

  local DEPLOYED_SHARED_SERVICE_JSON
  DEPLOYED_SHARED_SERVICE_JSON=$(get_deployed_shared_service_json "${TEMPLATE_NAME}")

  if ! is_shared_service_installed "${DEPLOYED_SHARED_SERVICE_JSON}"; then
    log::body "Shared service ${TEMPLATE_NAME} is not installed"
    log::h1 "Deploying new shared service ${TEMPLATE_NAME}"
    deploy_new_shared_service "${TEMPLATE_NAME}" "${TEMPLATE_VERSION}"
  elif does_shared_service_require_updating "${DEPLOYED_SHARED_SERVICE_JSON}" "${TEMPLATE_NAME}" "${TEMPLATE_VERSION}"; then
    log::h1 "Updating existing ${TEMPLATE_NAME} shared service"
    update_shared_service "${DEPLOYED_SHARED_SERVICE_JSON}" "${TEMPLATE_NAME}" "${TEMPLATE_VERSION}"
  fi

  log::h1 "Done"
}

function is_shared_service_installed() {
  local DEPLOYED_SHARED_SERVICE_JSON="${1:-}"
  local DEPLOYMENT_STATUS
  DEPLOYMENT_STATUS=$(echo "${DEPLOYED_SHARED_SERVICE_JSON}" | jq -r ".deploymentStatus")
  [[ -n "${DEPLOYED_SHARED_SERVICE_JSON}" && "${DEPLOYMENT_STATUS}" != "deleted" ]]
}

function does_shared_service_require_updating() {
  local DEPLOYED_SHARED_SERVICE_JSON="${1:?DEPLOYED_SHARED_SERVICE_JSON not set}"
  local TEMPLATE_NAME="${2:?TEMPLATE_NAME not set}"
  local TEMPLATE_VERSION="${3:?TEMPLATE_VERSION not set}"

  if [[ -z "${DEPLOYED_SHARED_SERVICE_JSON}" ]]; then
    return 0
  fi

  local DEPLOYED_VERSION
  DEPLOYED_VERSION=$(echo "${DEPLOYED_SHARED_SERVICE_JSON}" | jq -r ".templateVersion")

  local DEPLOYMENT_STATUS
  DEPLOYMENT_STATUS=$(echo "${DEPLOYED_SHARED_SERVICE_JSON}" | jq -r ".deploymentStatus")
  if [[ "${DEPLOYMENT_STATUS}" == "deployment_failed" ]]; then
    log::body "Shared service ${TEMPLATE_NAME} of version ${TEMPLATE_VERSION} has failed to deploy, attempting update"
    return 0
  elif [[ "${TEMPLATE_VERSION}" != "${DEPLOYED_VERSION}" ]]; then
    log::body "Shared service ${TEMPLATE_NAME} of version ${DEPLOYED_VERSION} requires updating to version ${TEMPLATE_VERSION}"
    return 0
  fi

  log::body "Shared service ${TEMPLATE_NAME} of version ${TEMPLATE_VERSION} is already deployed with a deployment status of ${DEPLOYMENT_STATUS}, no update required"
  return 1
}

function deploy_new_shared_service() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_VERSION="${2:?TEMPLATE_VERSION not set}"

  log::body "Deploying ${TEMPLATE_NAME} version ${TEMPLATE_VERSION}..."

  local TEMPLATE_JSON
  TEMPLATE_JSON="{
      \"templateName\": \"${TEMPLATE_NAME}\",
      \"properties\": {
          \"display_name\": \"${_FRIENDLY_NAME}\",
          \"description\": \"Automatically deployed '${TEMPLATE_NAME}'\",
          \"rule_collections\": [],
          \"network_rule_collections\": []
      }
    }"

  local DEPLOY_RESULT
  if ! DEPLOY_RESULT=$(cli::run shared-services new --definition-file - <<< "$TEMPLATE_JSON"); then
    echo "Failed to deploy shared service:"
    echo "${DEPLOY_RESULT}"
    exit 1
  fi
}

function update_shared_service() {
  local DEPLOYED_SHARED_SERVICE_JSON="${1:?DEPLOYED_SHARED_SERVICE_JSON not set}"
  local TEMPLATE_NAME="${2:?TEMPLATE_NAME not set}"
  local TEMPLATE_VERSION="${3:?TEMPLATE_VERSION not set}"

  local DEPLOYED_ID
  local DEPLOYED_ETAG

  DEPLOYED_ID=$(echo "${DEPLOYED_SHARED_SERVICE_JSON}" | jq -r ".id")
  DEPLOYED_ETAG=$(echo "${DEPLOYED_SHARED_SERVICE_JSON}" | jq -r "._etag")

  log::body "Updating ${TEMPLATE_NAME} version ${TEMPLATE_VERSION}..."

  cli::run shared-service "${DEPLOYED_ID}" update --etag "${DEPLOYED_ETAG}" --definition "{\"templateVersion\": \"${TEMPLATE_VERSION}\"}"
}

function get_deployed_shared_service_json() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"

  local GET_SHARED_SERVICES_RESULT
  if ! GET_SHARED_SERVICES_RESULT=$(cli::run --quiet shared-services list --output json 2>&1); then
    echo "Failed to get shared services ${TEMPLATE_NAME}"
    echo "${GET_SHARED_SERVICES_RESULT}"
    exit 1
  fi

  echo "${GET_SHARED_SERVICES_RESULT}" | jq -r ".sharedServices[] | select(.templateName == \"${TEMPLATE_NAME}\")"
}

main "$@"
