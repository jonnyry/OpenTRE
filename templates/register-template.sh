#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# ---------------------------------------------------------------------------
# Usage: register-template.sh --path <template_directory> --template-type <template_type> [--workspace-service-name <name>] [--dry-run]
#
# Options:
#   --path                    Path to the template directory (default: current directory)
#   --template-type           Template type: workspace, workspace_service, user_resource or shared_service
#   --workspace-service-name  The template name of the user resource (if registering a user_resource)
#   --dry-run                 Don't submit the template to the API, just output the payload
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../common/libraries/cli.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"
source "${SCRIPT_DIR}/../common/libraries/templates.sh"


dry_run="false"
path="."
template_type=""
workspace_service_name=""
template_yaml="template.yaml"

function main() {

  log::banner "templates/register-template.sh"

  cli::check_tre_cli_installed

  validate_args "$@"

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  log::h1 "Logging in to TRE CLI"
  local base_url
  base_url=$(opentre::determine_tre_url "${OPENTREID}" "${AZURE_LOCATION}")
  cli::log_in_tre_cli "${base_url}" "${AUTOMATION_ADMIN_CLIENT_ID}" "${AUTOMATION_ADMIN_CLIENT_SECRET}"

  local template_name
  local template_version
  local payload

  template_name=$(templates::get_template_name "${path}")
  template_version=$(templates::get_template_version "${path}")
  payload=$(templates::create_registration_template_json "${path}" "${template_type}")

  if [ "${dry_run}" == "true" ]; then
    echo "--dry-run specified - skipping bundle registration."
    echo "${payload}" | jq --color-output .
    exit 1
  fi

  check_existing_version "${template_name}" "${template_type}" "${template_version}" "${workspace_service_name}"

  cli::register_template_with_api "${payload}" "${template_type}" "${workspace_service_name}"

  verify_template_registration "${template_name}" "${template_type}" "${workspace_service_name}"
}

function validate_args() {
  if [ $# -eq 0 ]; then
    usage
  fi

  while [ "$1" != "" ]; do
    case $1 in
    --path)                    shift; path="${1:-}" ;;
    --template-type)           shift; templates::validate_template_type "${1:-}"; template_type="${1:-}" ;;
    --workspace-service-name)  shift; workspace_service_name="${1:-}" ;;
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
  get_result=$(cli::get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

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

function verify_template_registration() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local WORKSPACE_SERVICE_NAME="${3:-}"

  local get_result
  get_result=$(cli::get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

  if [[ -n "$(echo "$get_result" | jq -r '.id // empty')" ]]; then
    echo "Template registration verified successfully."
    exit 0
  else
    echo "Error verifying template registration: $get_result"
    exit 1
  fi
}



main "$@"
