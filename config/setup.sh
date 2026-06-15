#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMMON_DIR="${SCRIPT_DIR}/../common"

# shellcheck source=../common/logging.sh
source "${COMMON_DIR}/logging.sh"
# shellcheck source=../common/azure.sh
source "${COMMON_DIR}/azure.sh"
# shellcheck source=../common/manifest.sh
source "${COMMON_DIR}/manifest.sh"

CONFIG="$SCRIPT_DIR/config.yaml"
SCHEMA="$SCRIPT_DIR/libraries/schema.yaml"
MANIFEST="$SCRIPT_DIR/manifest.generated.env"
CONFIG_TOOL="python3 $SCRIPT_DIR/libraries/config_tool.py"

# ── Main ─────────────────────────────────────────────────────────────────────

main() {
  echo_banner "config/setup.sh"

  validate_config
  generate_manifest
  load_manifest

  echo ""
  read -r -p "  Set up GitHub service principal for CI/CD? (No if deploying locally only) [y/N] " REPLY
  echo ""

  if [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]; then
    create_service_principal
    push_secrets
  else
    echobody "Skipped GitHub service principal setup."
  fi
}

# ── Steps ─────────────────────────────────────────────────────────────────────

validate_config() {
  echoh1 "Validate config"
  $CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA"
}

generate_manifest() {
  echoh1 "Generating manifest"
  $CONFIG_TOOL generate --config "$CONFIG" --output "$MANIFEST"
}

check_subscription() {
  echoh1 "Checking az cli is logged in"
  check_subscription "$AZURE_SUBSCRIPTION_ID"
}

create_service_principal() {
  echoh1 "Creating Azure service principal (OIDC) for GitHub"

  SP_OUTPUT=$("$SCRIPT_DIR"/libraries/create-azure-sp-for-github.sh \
      --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
      --repo "$GITHUB_OWNER/$GITHUB_REPO" \
      --environment "$GITHUB_ENV" \
      --subscription "$AZURE_SUBSCRIPTION_ID" \
      --role "Owner")

  echo "$SP_OUTPUT"

  AZURE_SP_CLIENT_ID=$(echo "$SP_OUTPUT" | grep '^CLIENT_ID=' | cut -d'=' -f2-)

  if [[ -n "$AZURE_SP_CLIENT_ID" ]]; then
    echoh1 "Writing values back to ${CONFIG}"

    $CONFIG_TOOL set \
        --config "$CONFIG" \
        --key    auto_generated.azure_sp_client_id_github \
        --value  "$AZURE_SP_CLIENT_ID"

    $CONFIG_TOOL generate --config "$CONFIG" --output "$MANIFEST"
  fi
}

push_secrets() {
  local push_cmd="$SCRIPT_DIR/libraries/push-gh-secrets.sh push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

  echoh1 "Push secrets to GitHub?"
  echo ""
  echo "  Repo:        ${GITHUB_OWNER}/${GITHUB_REPO}"
  echo "  Environment: ${GITHUB_ENV}"
  echo ""
  read -r -p "  Would you like to upload secrets and variables to GitHub now? [y/N] " REPLY
  echo ""

  if [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]; then
    echoh1 "Pushing secrets to GitHub"
    $push_cmd
  else
    echoh1 "Skipped. To push secrets manually, run:"
    echo ""
    echo "  $push_cmd"
  fi
}

# ── Entry point ───────────────────────────────────────────────────────────────

main "$@"
