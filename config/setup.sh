#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

CONFIG="$SCRIPT_DIR/config.yaml"
GH_CLIENT_ID=""
SCHEMA="$SCRIPT_DIR/libraries/schema.yaml"
MANIFEST="$SCRIPT_DIR/$(manifest::get_manifest_filename)"
CONFIG_TOOL="python3 $SCRIPT_DIR/schema/config_tool.py"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "config/setup.sh"

  log::h1 "Validate config against schema"
  schema_validate_config

  log::h1 "Generating manifest"
  generate_manifest

  log::h1 "Loading manifest"
  manifest::load_manifest

  log::h1 "Azure service principal (OIDC) for GitHub"

  local GITHUB_IN_USE=false

  if log::user_confirm "Set up GitHub service principal for CI/CD? (No if deploying locally only)"; then
  
    GITHUB_IN_USE=true
    log::h1 "Checking az cli is logged in"
    az::check_subscription "$AZURE_SUBSCRIPTION_ID"

    log::h1 "Creating Azure service principal (OIDC) for GitHub"
    create_service_principal

    log::h1 "Assigning Azure roles to service principal"
    assign_roles
  else
    log::body "Skipped GitHub service principal setup."
  fi

  log::h1 "Re-generating manifest"
  generate_manifest

  if [[ $GITHUB_IN_USE == "true" ]]; then
    push_secrets
  fi

  log::h1 "Done"
}

# ── Steps ─────────────────────────────────────────────────────────────────────

schema_validate_config() {
  $CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA"
}

generate_manifest() {
  $CONFIG_TOOL to-manifest --config "$CONFIG" --output "$MANIFEST"
}

create_service_principal() {
  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/../common/scripts/azure-create-sp-for-github.sh \
      --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
      --repo "$GITHUB_OWNER/$GITHUB_REPO" \
      --environment "$GITHUB_ENV" \
      --subscription "$AZURE_SUBSCRIPTION_ID")

  GH_CLIENT_ID=$(echo "$SP_OUTPUT" | grep '^CLIENT_ID=' | cut -d'=' -f2-)

  if [[ -z "$GH_CLIENT_ID" ]]; then
    echo "Could not retrieve CLIENT_ID from service principal output" >&2
    exit 1
  fi

  log::h1 "Writing values back to ${CONFIG}"
  set_value_in_config "$CONFIG" "auto_generated.gh_client_id" "$GH_CLIENT_ID"
}

assign_roles() {
  "$SCRIPT_DIR"/../common/scripts/azure-assign-role.sh \
      --assignee "$GH_CLIENT_ID" \
      --role "Owner" \
      --subscription "$AZURE_SUBSCRIPTION_ID"

  "$SCRIPT_DIR"/../common/scripts/azure-assign-role.sh \
      --assignee "$GH_CLIENT_ID" \
      --role "Storage Blob Data Contributor" \
      --subscription "$AZURE_SUBSCRIPTION_ID"

  "$SCRIPT_DIR"/../common/scripts/azure-assign-role.sh \
      --assignee "$GH_CLIENT_ID" \
      --role "Key Vault Administrator" \
      --subscription "$AZURE_SUBSCRIPTION_ID"
}

set_value_in_config() {
  local CONFIG="${1:?CONFIG not set}"
  local KEY="${2:?KEY not set}"
  local VALUE="${3:?VALUE not set}"

  $CONFIG_TOOL set --config "$CONFIG" --key "$KEY" --value "$VALUE"
}

push_secrets() {
  local push_cmd="$SCRIPT_DIR/../common/scripts/push-gh-secrets.sh push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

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
