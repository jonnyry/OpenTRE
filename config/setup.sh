#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/bash.sh"
source "${SCRIPT_DIR}/../common/libraries/entra.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"

CONFIG="$SCRIPT_DIR/config.yaml"
SCHEMA="$SCRIPT_DIR/schema/schema.yaml"
MANIFEST="$SCRIPT_DIR/$(manifest::get_manifest_filename)"
CONFIG_TOOL="python3 $SCRIPT_DIR/schema/config_tool.py"

PREREQUISITE_ROLE="Owner"

DEPLOYMENT_ROLES=(
  "Owner"
  "Storage Blob Data Owner"
  "Key Vault Administrator"
)

OPENTRE_ADMIN_ROLE_NAME="TREAdmin"

PLACEHOLDER="__REPLACE__"

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {
  log::banner "config/setup.sh"

  log::h1 "Validate config"
  check_config_file_exists
  ensure_no_placeholders_in_config
  schema_validate_config_ignore_auto_generated

  log::h1 "Generating manifest"
  generate_manifest

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    OPENTREID \
    AZURE_SUBSCRIPTION_ID \
    AZURE_LOCATION \
    API_CLIENT_ID \
    API_CLIENT_SECRET \
    UI_CLIENT_ID \
    APPLICATION_ADMIN_CLIENT_ID \
    APPLICATION_ADMIN_CLIENT_SECRET \
    AUTOMATION_ADMIN_CLIENT_ID \
    AUTOMATION_ADMIN_CLIENT_SECRET \
    POSTGRES_ADMIN_GROUP_OBJECT_ID \
    POSTGRES_ADMIN_GROUP_NAME \
    DEPLOYING_USER_UPN \
    GH_CLIENT_ID \
    GITHUB_OWNER \
    GITHUB_REPO \
    GITHUB_ENV

  log::h1 "Checking az cli is logged in"
  az::check_subscription "$AZURE_SUBSCRIPTION_ID"

  log::h1 "Setting up application Entra identities"
  setup_application_authentication

  log::h1 "Checking user permissions for deployment from local machine"
  setup_local_deployment_authentication

  log::h1 "Setting up service principal for deployment from GitHub Actions"
  setup_github_deployment_authentication

  log::h1 "Re-validate config"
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

function ensure_no_placeholders_in_config() {
  if grep -q "$PLACEHOLDER" "$CONFIG"; then
    log::error "Config file contains placeholder values: $PLACEHOLDER"
    echo "Please replace all placeholder values in config/config.yaml with your values."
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

function setup_application_authentication() {
  local ALL_AUTHENTICATION_VALUES_PRESENT="false"
  if [[ -n "$API_CLIENT_ID"
        && -n "$API_CLIENT_SECRET"
        && -n "$UI_CLIENT_ID"
        && -n "$APPLICATION_ADMIN_CLIENT_ID"
        && -n "$APPLICATION_ADMIN_CLIENT_SECRET"
        && -n "$AUTOMATION_ADMIN_CLIENT_ID"
        && -n "$AUTOMATION_ADMIN_CLIENT_SECRET"
        && -n "$POSTGRES_ADMIN_GROUP_OBJECT_ID"
        && -n "$POSTGRES_ADMIN_GROUP_NAME" ]]; then
    ALL_AUTHENTICATION_VALUES_PRESENT="true"
  fi

  local ALL_SECRETS_PRESENT="false"
  if [[ -n "$API_CLIENT_SECRET"
        && -n "$APPLICATION_ADMIN_CLIENT_SECRET"
        && -n "$AUTOMATION_ADMIN_CLIENT_SECRET" ]]; then
    ALL_SECRETS_PRESENT="true"
  fi

  if $ALL_AUTHENTICATION_VALUES_PRESENT; then
    if ! log::user_confirm "Entra identities are already populated in config/config.yaml, re-run again?"; then
      log::body "Skipped Entra authentication setup."
      return
    fi
  fi

  local RESET_PASSWORD="true"

  if $ALL_SECRETS_PRESENT; then
    RESET_PASSWORD="false"
    if log::user_confirm "Would you like to reset the service principal secrets?"; then
      RESET_PASSWORD="true"
    fi
  fi

  log::h2 "Creating Application Administrator"
  create_application_admin

  log::h2 "Creating Automation Administrator"
  create_automation_admin

  log::h2 "Creating API and UI Applications"
  create_api_and_ui_apps

  log::h2 "Creating Postgres admin group"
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

  log::h2 "Writing values back to ${CONFIG}"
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

  log::h2 "Writing values back to ${CONFIG}"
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

  log::h2 "Writing values back to ${CONFIG}"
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

  log::h2 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.postgres_admin_group_object_id" "$POSTGRES_ADMIN_GROUP_OBJECT_ID"
  set_value_in_config "$CONFIG" "auto_generated.postgres_admin_group_name" "$POSTGRES_ADMIN_GROUP_NAME"
}

function setup_local_deployment_authentication() {

  local USER_ID
  local USER_UPN
  local IS_SELF="true"

  if [[ -n "$DEPLOYING_USER_UPN" ]]; then
    USER_UPN="$DEPLOYING_USER_UPN"
    USER_ID=$(entra::get_user_id_by_upn "$USER_UPN")
    IS_SELF="false"

    echo -e "\nUser: ${USER_UPN} (specified in config/config.yaml)"

  else
    USER_ID=$(entra::get_signed_in_user_id)
    USER_UPN=$(entra::get_signed_in_user_upn)

    echo -e "\nUser: ${USER_UPN} (signed-in user)"
  fi

  log::h2 "Checking Postgres admin group membership"

  if entra::is_user_in_security_group "$USER_ID" "$POSTGRES_ADMIN_GROUP_NAME"; then
    echo " [OK]   Member of security group: $POSTGRES_ADMIN_GROUP_NAME"
  else
    echo -e "\n Adding user ${USER_UPN} to Postgres admin group ${POSTGRES_ADMIN_GROUP_NAME}"

    entra::add_user_to_security_group "$USER_ID" "$POSTGRES_ADMIN_GROUP_NAME"
  fi

  log::h2 "Checking Azure roles"

  local MISSING_ROLES=()

  for DEPLOYMENT_ROLE in "${DEPLOYMENT_ROLES[@]}"; do
    if az::does_user_have_role "$USER_ID" "/subscriptions/$AZURE_SUBSCRIPTION_ID" "$DEPLOYMENT_ROLE"; then
      echo " [OK]   Azure Role: $DEPLOYMENT_ROLE"
    else
      MISSING_ROLES+=("$DEPLOYMENT_ROLE")
      echo " [FAIL] Azure Role: $DEPLOYMENT_ROLE"
    fi
  done

  if [[ ${#MISSING_ROLES[@]} -gt 0 ]]; then

    if [[ "$IS_SELF" == "true" ]] && bash::arr_contains "$PREREQUISITE_ROLE" "${MISSING_ROLES[@]}"; then
      echo -e "\nError: User ${USER_UPN} does not have the pre-requisite '$PREREQUISITE_ROLE' role."
      echo "       Please contact your Azure subscription administrator to assign $PREREQUISITE_ROLE."
      exit 1
    fi

    if log::user_confirm "Assign user ${USER_UPN} the missing permissions for local deployment: ($(bash::arr_to_csv "${MISSING_ROLES[@]}"))?"; then
      for MISSING_ROLE in "${MISSING_ROLES[@]}"; do
        echo " Assigning role ${MISSING_ROLE} to user ${USER_UPN}"
        az::run --quiet role assignment create --assignee "${USER_ID}" --role "${MISSING_ROLE}" --scope "/subscriptions/${AZURE_SUBSCRIPTION_ID}" --output none --only-show-errors
      done
    else
      log::h2 "Please note: deployment as user ${USER_UPN} will currently fail. To grant the missing roles, run:\n"

      for MISSING_ROLE in "${MISSING_ROLES[@]}"; do
        echo "az role assignment create --assignee ${USER_ID} --role \"${MISSING_ROLE}\" --scope /subscriptions/${AZURE_SUBSCRIPTION_ID}"
      done

    fi
  fi

  log::h2 "Checking Open TRE roles"

  local API_APP_SP_ID
  API_APP_SP_ID=$(entra::get_service_principal_id_by_appid "$API_CLIENT_ID")

  local TRE_ADMIN_ROLE_ID
  TRE_ADMIN_ROLE_ID=$(entra::get_app_role_id "$API_CLIENT_ID" "$OPENTRE_ADMIN_ROLE_NAME")

  if entra::is_user_assigned_app_role "$USER_ID" "$API_APP_SP_ID" "$TRE_ADMIN_ROLE_ID"; then
    echo " [OK]   Open TRE Role: $OPENTRE_ADMIN_ROLE_NAME"
  else
    echo -e "\n Assigning user ${USER_UPN} the $OPENTRE_ADMIN_ROLE_NAME role"

    entra::assign_app_role_to_user "$USER_ID" "$API_APP_SP_ID" "$TRE_ADMIN_ROLE_ID"
  fi
}

function setup_github_deployment_authentication() {

  if [[ -z "$GITHUB_OWNER" || -z "$GITHUB_REPO" || -z "$GITHUB_ENV" ]]; then
    log::body "Skipped GitHub deployment service principal setup (github entries not set in config/config.yaml)."
    return
  fi

  if [[ -n "$GH_CLIENT_ID" ]]; then
    if ! log::user_confirm "GitHub deployment service principal is already populated in config/config.yaml, re-run again?"; then
      log::body "Skipped GitHub deployment service principal setup."
      return
    fi
  else
    if ! log::user_confirm "Set up service principal for GitHub Actions deploymment? (No if deploying locally only)"; then
      log::body "Skipped GitHub deployment service principal setup."
      return
    fi
  fi

  log::h2 "Creating Azure service principal (OIDC) for GitHub Actions deployment"
  create_github_service_principal

  log::h2 "Granting Azure permissions to GitHub service principal"
  assign_roles_to_gh_service_principal
}

function create_github_service_principal() {
  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/entra/entra-create-sp-for-github.sh \
      --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
      --repo "$GITHUB_OWNER/$GITHUB_REPO" \
      --environment "$GITHUB_ENV" \
      --subscription "$AZURE_SUBSCRIPTION_ID")

  GH_CLIENT_ID=$(bash::parse_output "GH_CLIENT_ID" "$SP_OUTPUT" true)

  log::h2 "Writing values back to ${CONFIG}"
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

  if [[ -z "$GITHUB_OWNER" || -z "$GITHUB_REPO" || -z "$GITHUB_ENV" || -z "$GH_CLIENT_ID" ]]; then
    return
  fi

  local push_script
  push_script=$(realpath "$SCRIPT_DIR/../common/scripts/push-gh-secrets.sh")

  local push_cmd="$push_script push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

  log::h1 "Push secrets to GitHub?"
  echo ""
  echo "  Repo:        ${GITHUB_OWNER}/${GITHUB_REPO}"
  echo "  Environment: ${GITHUB_ENV}"

  if log::user_confirm "Would you like to upload secrets and variables to GitHub now?"; then
    log::h2 "Pushing secrets to GitHub"
    $push_cmd
  else
    log::h2 "Skipped. To push secrets manually, run:"
    echo ""
    echo "  $push_cmd"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main "$@"
