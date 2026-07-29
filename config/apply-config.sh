#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/bash.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"

CONFIG="$SCRIPT_DIR/config.yaml"
SCHEMA="$SCRIPT_DIR/schema/schema.yaml"
MANIFEST="$SCRIPT_DIR/$(manifest::get_manifest_filename)"
CONFIG_TOOL="python3 $SCRIPT_DIR/schema/config_tool.py"

DEPLOYMENT_ROLES=(
  "Owner"
  "Storage Blob Data Contributor"
  "Key Vault Administrator"
)

GH_CLIENT_ID=""
API_CLIENT_ID=""
API_CLIENT_SECRET=""
UI_CLIENT_ID=""
POSTGRES_ADMIN_GROUP_OBJECT_ID=""
POSTGRES_ADMIN_GROUP_NAME=""

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {
  log::banner "config/apply-config.sh"

  log::h1 "Check config file"
  check_config_file_exists

  log::h1 "Validate config against schema"
  schema_validate_config_ignore_auto_generated

  log::h1 "Generating manifest"
  generate_manifest

  log::h1 "Loading manifest"
  manifest::load_manifest "verbose"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "$AZURE_SUBSCRIPTION_ID"

  log::h1 "Setting up Entra authentication"
  setup_entra_authentication

  log::h1 "Azure service principal (OIDC) for GitHub"

  if log::user_confirm "Set up GitHub deployment service principal for CI/CD? (No if deploying locally only)"; then

    log::h1 "Creating Azure service principal (OIDC) for GitHub"
    create_github_service_principal

    log::h1 "Granting Azure permissions to GitHub service principal"
    assign_roles_to_gh_service_principal
  else
    log::body "Skipped GitHub deployment service principal setup"
  fi

  log::h1 "Validate config against schema"
  schema_validate_config

  log::h1 "Re-generating manifest"
  generate_manifest

  push_secrets

  log::h1 "Done"
}

# ── Steps ─────────────────────────────────────────────────────────────────────

function check_config_file_exists() {
  if [[ ! -f "$CONFIG" ]]; then
    log::error "Config file not found: $CONFIG"
    echo "Please create a config/config.yaml file based on the template config/config.sample.yaml"
    exit 1
  fi
}

function schema_validate_config() {
  $CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA"
}

function schema_validate_config_ignore_auto_generated() {
  $CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA" --ignore-auto-generated
}

function generate_manifest() {
  $CONFIG_TOOL to-manifest --config "$CONFIG" --output "$MANIFEST"
}

function setup_entra_authentication() {
  if [[ -n "$API_CLIENT_ID" && -n "$API_CLIENT_SECRET" && -n "$UI_CLIENT_ID"
        && -n "$APPLICATION_ADMIN_CLIENT_ID" && -n "$APPLICATION_ADMIN_CLIENT_SECRET"
        && -n "$AUTOMATION_ADMIN_CLIENT_ID" && -n "$AUTOMATION_ADMIN_CLIENT_SECRET"
        && -n "$POSTGRES_ADMIN_GROUP_OBJECT_ID" && -n "$POSTGRES_ADMIN_GROUP_NAME" ]]; then
    if ! log::user_confirm "Entra identities are already populated in config/config.yaml, re-run again?"; then
      log::body "Skipped Entra authentication setup."
      return
    fi
  fi

  local RESET_PASSWORD="false"
  [[ -z "$API_CLIENT_SECRET" || -z "$APPLICATION_ADMIN_CLIENT_SECRET" || -z "$AUTOMATION_ADMIN_CLIENT_SECRET" ]] && RESET_PASSWORD="true"

  if [[ -n "$API_CLIENT_SECRET" && -n "$APPLICATION_ADMIN_CLIENT_SECRET" && -n "$AUTOMATION_ADMIN_CLIENT_SECRET" ]]; then
    if log::user_confirm "Would you like to reset the service principal secrets?"; then
      RESET_PASSWORD="true"
    fi
  fi

  log::h1 "Creating Application Administrator"
  create_application_admin

  log::h1 "Creating Automation Administrator"
  create_automation_admin

  log::h1 "Creating API and UI Applications"
  create_api_and_ui_apps

  log::h1 "Creating Postgres admin group"
  create_postgres_admin_group
}

function create_application_admin() {

  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-application-admin.sh \
      --name "${OPENTREID}" \
      --admin-consent \
      --reset-password "$RESET_PASSWORD" \
      --auto-workspace-group-creation "${AUTO_WORKSPACE_GROUP_CREATION}" \
      --auto-grant-workspace-consent "${AUTO_GRANT_WORKSPACE_CONSENT}")

  APPLICATION_ADMIN_CLIENT_ID=$(bash::parse_output "APPLICATION_ADMIN_CLIENT_ID" "$SP_OUTPUT" true)
  APPLICATION_ADMIN_CLIENT_SECRET=$(bash::parse_output "APPLICATION_ADMIN_CLIENT_SECRET" "$SP_OUTPUT" "$RESET_PASSWORD")

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.application_admin_client_id" "$APPLICATION_ADMIN_CLIENT_ID"
  [[ -z "$APPLICATION_ADMIN_CLIENT_SECRET" ]] || set_value_in_config "$CONFIG" "auto_generated.application_admin_client_secret" "$APPLICATION_ADMIN_CLIENT_SECRET"
}

function create_automation_admin() {

  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-automation-admin.sh \
      --name "${OPENTREID}" \
      --reset-password "$RESET_PASSWORD")

  AUTOMATION_ADMIN_CLIENT_ID=$(bash::parse_output "AUTOMATION_ADMIN_CLIENT_ID" "$SP_OUTPUT" true)
  AUTOMATION_ADMIN_CLIENT_SECRET=$(bash::parse_output "AUTOMATION_ADMIN_CLIENT_SECRET" "$SP_OUTPUT" "$RESET_PASSWORD")

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.automation_admin_client_id" "$AUTOMATION_ADMIN_CLIENT_ID"
  [[ -z "$AUTOMATION_ADMIN_CLIENT_SECRET" ]] || set_value_in_config "$CONFIG" "auto_generated.automation_admin_client_secret" "$AUTOMATION_ADMIN_CLIENT_SECRET"
}

function create_api_and_ui_apps() {
  local OPENTRE_URL
  OPENTRE_URL=$(opentre::determine_tre_url "$OPENTREID" "$AZURE_LOCATION")

  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-api-and-ux-apps.sh \
      --name "${OPENTREID}" \
      --tre-url "${OPENTRE_URL}" \
      --admin-consent \
      --automation-clientid "${AUTOMATION_ADMIN_CLIENT_ID}" \
      --reset-password "$RESET_PASSWORD")

  API_CLIENT_ID=$(bash::parse_output "API_CLIENT_ID" "$SP_OUTPUT" true)
  API_CLIENT_SECRET=$(bash::parse_output "API_CLIENT_SECRET" "$SP_OUTPUT" "$RESET_PASSWORD")
  UI_CLIENT_ID=$(bash::parse_output "UI_CLIENT_ID" "$SP_OUTPUT" true)

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.api_client_id" "$API_CLIENT_ID"
  [[ -z "$API_CLIENT_SECRET" ]] || set_value_in_config "$CONFIG" "auto_generated.api_client_secret" "$API_CLIENT_SECRET"
  set_value_in_config "$CONFIG" "auto_generated.ui_client_id" "$UI_CLIENT_ID"
}

function create_postgres_admin_group() {
  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-postgres-admin-group.sh \
      --name "${OPENTREID}")

  POSTGRES_ADMIN_GROUP_OBJECT_ID=$(bash::parse_output "POSTGRES_ADMIN_GROUP_OBJECT_ID" "$SP_OUTPUT" true)
  POSTGRES_ADMIN_GROUP_NAME=$(bash::parse_output "POSTGRES_ADMIN_GROUP_NAME" "$SP_OUTPUT" true)

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.postgres_admin_group_object_id" "$POSTGRES_ADMIN_GROUP_OBJECT_ID"
  set_value_in_config "$CONFIG" "auto_generated.postgres_admin_group_name" "$POSTGRES_ADMIN_GROUP_NAME"
}

function create_github_service_principal() {
  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-sp-for-github.sh \
      --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
      --repo "$GITHUB_OWNER/$GITHUB_REPO" \
      --environment "$GITHUB_ENV" \
      --subscription "$AZURE_SUBSCRIPTION_ID")

  GH_CLIENT_ID=$(bash::parse_output "GH_CLIENT_ID" "$SP_OUTPUT" true)

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.gh_client_id" "$GH_CLIENT_ID"
}

function assign_roles_to_gh_service_principal() {
  local DEPLOYMENT_ROLE
  for DEPLOYMENT_ROLE in "${DEPLOYMENT_ROLES[@]}"; do
    log::h2 "Assigning role ${DEPLOYMENT_ROLE} to GitHub service principal"

    "$SCRIPT_DIR"/../common/scripts/azure-assign-role.sh \
        --assignee "$GH_CLIENT_ID" \
        --role "$DEPLOYMENT_ROLE" \
        --subscription "$AZURE_SUBSCRIPTION_ID"
  done

  log::h2 "Adding GitHub service principal to Postgres admin group"
  "$SCRIPT_DIR"/../common/scripts/entra/entra-create-postgres-admin-group.sh \
      --name "${OPENTREID}" --sp-app-id "${GH_CLIENT_ID}" >/dev/null
}

function set_value_in_config() {
  local CONFIG="${1:?CONFIG not set}"
  local KEY="${2:?KEY not set}"
  local VALUE="${3:?VALUE not set}"

  $CONFIG_TOOL set --config "$CONFIG" --key "$KEY" --value "$VALUE"
}

function push_secrets() {
  local push_script
  push_script=$(realpath "$SCRIPT_DIR/../common/scripts/push-gh-secrets.sh")

  local push_cmd="$push_script push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

  log::h1 "Push secrets to GitHub?"
  echo ""
  echo "  Repo:        ${GITHUB_OWNER}/${GITHUB_REPO}"
  echo "  Environment: ${GITHUB_ENV}"

  if log::user_confirm "Would you like to upload secrets and variables to GitHub now?"; then
    log::h1 "Pushing secrets to GitHub"
    $push_cmd
  else
    log::h1 "Skipped. To push secrets manually, run:"
    echo ""
    echo "  $push_cmd"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main "$@"
