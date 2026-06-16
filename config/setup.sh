#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

CONFIG="$SCRIPT_DIR/config.yaml"
SCHEMA="$SCRIPT_DIR/libraries/schema.yaml"
MANIFEST="$SCRIPT_DIR/$(manifest::get_manifest_filename)"
CONFIG_TOOL="python3 $SCRIPT_DIR/libraries/config_tool.py"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  log::banner "config/setup.sh"

  schema_validate_config
  generate_manifest
  load_manifest

  if log::user_confirm "Set up GitHub service principal for CI/CD? (No if deploying locally only)"; then
  
    log::h1 "Checking az cli is logged in"
    az::check_subscription "$AZURE_SUBSCRIPTION_ID"

    create_service_principal
    generate_manifest
    push_secrets
    
  else
    log::body "Skipped GitHub service principal setup."
  fi
}

# ── Steps ─────────────────────────────────────────────────────────────────────

schema_validate_config() {
  log::h1 "Validate config against schema"
  $CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA"
}

generate_manifest() {
  log::h1 "Generating manifest"
  $CONFIG_TOOL generate --config "$CONFIG" --output "$MANIFEST"
}

load_manifest() {
  log::h1 "Loading manifest"
  manifest::load_manifest
}

create_service_principal() {
  log::h1 "Creating Azure service principal (OIDC) for GitHub"

  local SP_OUTPUT
  SP_OUTPUT=$("$SCRIPT_DIR"/libraries/create-azure-sp-for-github.sh \
      --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
      --repo "$GITHUB_OWNER/$GITHUB_REPO" \
      --environment "$GITHUB_ENV" \
      --subscription "$AZURE_SUBSCRIPTION_ID" \
      --role "Owner")

  echo "$SP_OUTPUT"

  local AZURE_SP_CLIENT_ID
  AZURE_SP_CLIENT_ID=$(echo "$SP_OUTPUT" | grep '^CLIENT_ID=' | cut -d'=' -f2-)

  if [[ -n "$AZURE_SP_CLIENT_ID" ]]; then
    log::h1 "Writing values back to ${CONFIG}"

    $CONFIG_TOOL set \
        --config "$CONFIG" \
        --key    auto_generated.azure_sp_client_id_github \
        --value  "$AZURE_SP_CLIENT_ID"
  fi
}

push_secrets() {
  local push_cmd="$SCRIPT_DIR/libraries/push-gh-secrets.sh push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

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
