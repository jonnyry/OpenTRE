#!/bin/bash

function cli::check_tre_cli_installed() {
  if ! command -v tre &> /dev/null; then
    echo "tre command not found. Please install the Open TRE cli using cli/install-cli.sh"
    exit 1
  fi
}

function cli::log_in_tre_cli() {
  local BASE_URL="${1:?BASE_URL not set}"
  local AUTOMATION_ADMIN_CLIENT_ID="${2:?AUTOMATION_ADMIN_CLIENT_ID not set}"
  local AUTOMATION_ADMIN_CLIENT_SECRET="${3:?AUTOMATION_ADMIN_CLIENT_SECRET not set}"

  tre login client-credentials --base-url "${BASE_URL}" --client-id "$AUTOMATION_ADMIN_CLIENT_ID" --client-secret "$AUTOMATION_ADMIN_CLIENT_SECRET" --no-verify
}

function cli::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "tre $*" >&2
  fi

  tre "$@"
}

function cli::get_template_from_api() {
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

function cli::register_template_with_api() {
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

