#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# ---------------------------------------------------------------------------
# Usage: register-template.sh --path <template_directory> --template-type <template_type> [--workspace-service-name <name>] [--current] [--verify] [--dry-run]
#
# Options:
#   --path                    Path to the template directory (default: current directory)
#   --template-type           Template type: workspace, workspace_service, user_resource or shared_service
#   --workspace-service-name  The template name of the user resource (if registering a user_resource)
#   --current                 Make this the currently deployed version of this template
#   --verify                  Verify registration with the API
#   --dry-run                 Don't submit the template to the API, just output the payload
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"

current="false"
verify="false"
dry_run="false"
path="."
template_type=""
workspace_service_name=""
template_yaml="template.yaml"

function main() {

  log::banner "templates/register-template.sh"

  check_tre_cli_installed

  validate_args "$@"

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  log::h1 "Logging in to TRE CLI"
  log_in_tre_cli

  local template_name
  local template_version
  local payload

  template_name=$(get_template_name "${path}/${template_yaml}")
  template_version=$(get_template_version "${path}/${template_yaml}")
  payload=$(create_registration_template_json "${path}/${template_yaml}" "${path}/template_schema.json" "${current}" "${template_type}")

  if [ "${dry_run}" == "true" ]; then
    echo "--dry-run specified - skipping bundle registration."
    echo "${payload}" | jq --color-output .
    exit 1
  fi

  check_existing_version "${template_name}" "${template_type}" "${template_version}" "${workspace_service_name}"

  register_template_with_api "${payload}" "${template_type}" "${workspace_service_name}"

  if [[ "${verify}" = "true" ]]; then
    verify_template_registration "${template_name}" "${template_type}" "${workspace_service_name}"
  fi
}

function validate_args() {
  if [ $# -eq 0 ]; then
    usage
  fi

  while [ "$1" != "" ]; do
    case $1 in
    --path)                    shift; path="${1:-}" ;;
    --template-type)           shift; validate_template_type "${1:-}"; template_type="${1:-}" ;;
    --workspace-service-name)  shift; workspace_service_name="${1:-}" ;;
    --current)                 current="true" ;;
    --verify)                  verify="true" ;;
    --dry-run)                 dry_run="true" ;;
    *) echo "Unexpected argument: '$1'"; usage ;;
    esac

    [[ -z "${2:-}" ]] && break
    shift
  done

  if [[ -z ${template_type:-} ]]; then
    echo -e "No template type provided\n"
    usage
  fi

  if [ "${template_type}" == "user_resource" ] && [ -z "${workspace_service_name:-}" ]; then
    echo -e "You must supply a workspace service_name name if you would like to automatically register the user_resource template\n"
    usage
  fi

  if [ ! -d "${path}" ]; then
    echo -e "${path} is not a directory\n"
    usage
  fi

  if [ ! -f "${path}/${template_yaml}" ]; then
    echo -e "No ${template_yaml} found in ${path}\n"
    usage
  fi
}

function check_tre_cli_installed() {
  if ! command -v tre &> /dev/null; then
    echo "tre command not found. Please install the Open TRE cli using cli/install-cli.sh"
    exit 1
  fi
}

function log_in_tre_cli() {
  local BASE_URL
  BASE_URL=$(opentre::determine_tre_url "${OPENTREID}" "${AZURE_LOCATION}")

  tre login client-credentials --base-url "${BASE_URL}" --client-id "$AUTOMATION_ADMIN_CLIENT_ID" --client-secret "$AUTOMATION_ADMIN_CLIENT_SECRET" --no-verify
}

function usage() {
  awk '/^# ---/{c++; next} c==1' "$0" | sed -E 's/^# ?//'
  exit 1
}


function check_existing_version() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local TEMPLATE_VERSION="${3:?TEMPLATE_VERSION not set}"
  local WORKSPACE_SERVICE_NAME="${4:-}"

  local get_result
  get_result=$(get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

  if [[ -n "$(echo "$get_result" | jq -r '.id // empty')" ]]; then
    # 'id' was returned - so we successfully got the template from the API. Now check the version
    local EXISTING_VERSION

    EXISTING_VERSION="$(echo "$get_result" | jq -r .version)"

    if [[ "$TEMPLATE_VERSION" == "$EXISTING_VERSION" ]]; then
      echo "A template with this version already exists."
      exit 0
    elif [[ "$(printf '%s\n' "$TEMPLATE_VERSION" "$EXISTING_VERSION" | sort -V | head -n1)" != "$EXISTING_VERSION" ]]; then
      echo "A newer version of this template already exists (existing: $EXISTING_VERSION, attempted: $TEMPLATE_VERSION). Registration aborted."
      exit 1
    fi
  else
    local error_code
    error_code=$(echo "$get_result" | jq -r .status_code)
    # 404 Not Found error at this point is fine => we want to continue to register the template
    # For other errors, show the error and exit with non-zero result
    if [[ "$error_code" != "404" ]]; then
      echo "Error checking for existing template: $get_result"
      exit 1
    fi
  fi
}

function validate_template_type() {
  local TEMPLATE_TYPE="${1:?TEMPLATE_TYPE not set}"

  local valid_template_types=(workspace workspace_service user_resource shared_service)

  if [[ " ${valid_template_types[*]} " != *" $TEMPLATE_TYPE "* ]]; then
    echo "Template type must be one of: ${valid_template_types[*]}, not '$TEMPLATE_TYPE'"
    exit 1
  fi
}

function get_template_from_api() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local WORKSPACE_SERVICE_NAME="${3:-}"

  local GET_RESULT=""
  case "${TEMPLATE_TYPE}" in
    ("workspace") GET_RESULT=$(tre workspace-template "$TEMPLATE_NAME" show --output json) || echo ;;
    ("workspace_service") GET_RESULT=$(tre workspace-service-template "$TEMPLATE_NAME" show --output json) || echo ;;
    ("user_resource") GET_RESULT=$(tre workspace-service-template "$WORKSPACE_SERVICE_NAME" user-resource-template "$TEMPLATE_NAME" show --output json) || echo ;;
    ("shared_service") GET_RESULT=$(tre shared-service-template "$TEMPLATE_NAME" show --output json) || echo ;;
  esac
  echo "$GET_RESULT"
}

function register_template_with_api() {
  local PAYLOAD="${1:?PAYLOAD not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local WORKSPACE_SERVICE_NAME="${3:-}"

  case "${TEMPLATE_TYPE}" in
    ("workspace") tre workspace-templates new --definition "$PAYLOAD" ;;
    ("workspace_service") tre workspace-service-templates new --definition "$PAYLOAD" ;;
    ("user_resource") tre workspace-service-template "$WORKSPACE_SERVICE_NAME" user-resource-templates new --definition "$PAYLOAD" ;;
    ("shared_service") tre shared-service-templates new --definition "$PAYLOAD" ;;
  esac
}

function verify_template_registration() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local WORKSPACE_SERVICE_NAME="${3:-}"

  local get_result
  get_result=$(get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

  if [[ -n "$(echo "$get_result" | jq -r '.id // empty')" ]]; then
    echo "Template registration verified successfully."
    exit 0
  else
    echo "Error verifying template registration: $get_result"
    exit 1
  fi
}

function create_registration_template_json() {
  local TEMPLATE_FILE="${1:?TEMPLATE_FILE not set}"
  local TEMPLATE_SCHEMA_FILE="${2:?TEMPLATE_SCHEMA_FILE not set}"
  local CURRENT="${3:?CURRENT not set}"
  local TEMPLATE_TYPE="${4:?TEMPLATE_TYPE not set}"

  local explain_json
  explain_json=$(get_porter_explain_json "${TEMPLATE_FILE}")

  local payload
  payload=$(echo "${explain_json}" | jq --slurpfile json_schema "${TEMPLATE_SCHEMA_FILE}" --arg current "${CURRENT}" --arg template_type "${TEMPLATE_TYPE}" '. + {"json_schema": $json_schema[0], "resourceType": $template_type, "current": $current}')
  echo "$payload"
}

# emulated version of the porter explain command, in order to keep our final template registration
# payload consistent with the previous version. may change in future
#
# explain_json=$(porter explain --reference "${acr_name}${acr_domain_suffix}"/"$(yq eval '.name' porter.yaml)":v"$(yq eval '.version' porter.yaml)" -o json)
#
function get_porter_explain_json() {
  local TEMPLATE_FILE="${1:?TEMPLATE_FILE not set}"

  local explain_json
  explain_json=$(yq -o=json '{
    "name": .name,
    "description": .description,
    "version": (.version | tostring),
    "porterVersion": "",
    "parameters": [(.inputs // [])[] | .names[] | {"name": .name, "type": "string", "default": null, "applyTo": "All Actions", "description": "", "required": false, "sensitive": false}],
    "credentials": [],
    "outputs": [(.outputs // [])[] | {"name": .name, "type": "string", "applyTo": (.applyTo | join(",")), "description": ""}],
    "mixins": []
  }' "$TEMPLATE_FILE")

  echo "$explain_json"
}

function get_template_name() {
  local TEMPLATE_FILE="${1:?TEMPLATE_FILE not set}"
  yq -r '.name' "$TEMPLATE_FILE"
}

function get_template_version() {
  local TEMPLATE_FILE="${1:?TEMPLATE_FILE not set}"
  yq -r '.version' "$TEMPLATE_FILE"
}

main "$@"
