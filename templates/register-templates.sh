#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../common/libraries/cli.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"
source "${SCRIPT_DIR}/../common/libraries/templates.sh"

_TEMPLATE="all"

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {

  log::banner "templates/register-templates.sh"

  parse_args "$@"

  [[ "$_TEMPLATE" != "all" ]] && log::h1 "Registering template: $_TEMPLATE"

  local TEMPLATE_PATHS
  templates::get_template_paths TEMPLATE_PATHS

  if [[ "$_TEMPLATE" != "all" ]] && ! templates::is_valid_template_path "$_TEMPLATE"; then
    log::error "'$_TEMPLATE' not recognised. Valid values: all ${TEMPLATE_PATHS[*]}"
    exit 1
  fi

  cli::check_tre_cli_installed

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  log::h1 "Logging in to TRE CLI"
  local base_url
  base_url=$(opentre::determine_tre_url "${OPENTREID}" "${AZURE_LOCATION}")
  cli::log_in_tre_cli "${base_url}" "${AUTOMATION_ADMIN_CLIENT_ID}" "${AUTOMATION_ADMIN_CLIENT_SECRET}"

  log::h1 "Registering templates"

  local TEMPLATE_PATH
  for TEMPLATE_PATH in "${TEMPLATE_PATHS[@]}"; do

    if [[ "$_TEMPLATE" != "all" && "$_TEMPLATE" != "$TEMPLATE_PATH" ]]; then
      continue
    fi

    log::h2 "Register template $TEMPLATE_PATH"

    local TEMPLATE_NAME
    local TEMPLATE_VERSION
    local TEMPLATE_TYPE
    local PAYLOAD

    TEMPLATE_NAME=$(templates::get_template_name "${SCRIPT_DIR}/${TEMPLATE_PATH}")
    TEMPLATE_VERSION=$(templates::get_template_version "${SCRIPT_DIR}/${TEMPLATE_PATH}")
    TEMPLATE_TYPE=$(templates::get_template_type "${SCRIPT_DIR}/${TEMPLATE_PATH}")
    WORKSPACE_SERVICE_NAME=$(templates::get_template_workspace_service "${SCRIPT_DIR}/${TEMPLATE_PATH}")

    log::body "Template name:     $TEMPLATE_NAME"
    log::body "Template version:  $TEMPLATE_VERSION"
    log::body "Template type:     $TEMPLATE_TYPE"

    if [[ -n "$WORKSPACE_SERVICE_NAME" ]]; then
      log::body "Workspace service: $WORKSPACE_SERVICE_NAME"
    fi

    log::body ""

    PAYLOAD=$(templates::create_registration_template_json "${SCRIPT_DIR}/${TEMPLATE_PATH}" "${TEMPLATE_TYPE}")

    if check_existing_version "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${TEMPLATE_VERSION}" "${WORKSPACE_SERVICE_NAME}"; then
      cli::register_template_with_api "${PAYLOAD}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}"
      verify_template_registration "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}"
    else
      log::body "Skipping registration."
      continue
    fi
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

function check_existing_version() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local TEMPLATE_VERSION="${3:?TEMPLATE_VERSION not set}"
  local WORKSPACE_SERVICE_NAME="${4:-}"

  local get_result
  get_result=$(cli::get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

  if [[ -n "$(echo "$get_result" | jq -r '.id // empty')" ]]; then
    local EXISTING_VERSION

    EXISTING_VERSION="$(echo "$get_result" | jq -r .version)"

    if [[ "$TEMPLATE_VERSION" == "$EXISTING_VERSION" ]]; then
      log::body "A template with this version already exists."
      return 1
    elif [[ "$(printf '%s\n' "$TEMPLATE_VERSION" "$EXISTING_VERSION" | sort -V | head -n1)" != "$EXISTING_VERSION" ]]; then
      log::error "A newer version of this template already exists (existing: $EXISTING_VERSION, attempted: $TEMPLATE_VERSION). Registration aborted."
      exit 1
    fi
  else
    local error_code
    error_code=$(echo "$get_result" | jq -r .status_code)
    # 404 Not Found error at this point is fine => we want to continue to register the template
    # For other errors, show the error and exit with non-zero result
    if [[ "$error_code" != "404" ]]; then
      log::error "Error checking for existing template: $get_result"
      exit 1
    fi
  fi
  return 0
}

function verify_template_registration() {
  local TEMPLATE_NAME="${1:?TEMPLATE_NAME not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"
  local WORKSPACE_SERVICE_NAME="${3:-}"

  local get_result
  get_result=$(cli::get_template_from_api "${TEMPLATE_NAME}" "${TEMPLATE_TYPE}" "${WORKSPACE_SERVICE_NAME}")

  if [[ -n "$(echo "$get_result" | jq -r '.id // empty')" ]]; then
    log::body "Template registration verified successfully."
  else
    log::error "Error verifying template registration: $get_result"
    exit 1
  fi
}



main "$@"
