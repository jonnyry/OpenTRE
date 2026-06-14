#!/usr/bin/env bash
#
# bootstrap.sh
#
# Bootstraps the Azure infrastructure and GitHub secrets for this deployment.
#
# config.yaml
#     │
#     ▼
# libraries/config_tool.py validate  ──► validates config against schema.yaml
#     │
#     ▼
# libraries/config_tool.py generate  ──► writes github-manifest.generated.env
#     │
#     ▼
# libraries/create-azure-sp-for-github.sh  ──► creates app registration + federated credential
#                                          ──► writes CLIENT_ID back to config.yaml
#                                          ──► regenerates github-manifest.generated.env
#     │
#     ▼
# libraries/push-gh-secrets.sh  ──► sources github-manifest.generated.env, pushes to GitHub
#
# Usage:
#   ./bootstrap.sh

RESET='\033[0m'
BLUE='\033[0;34m'
BOLD='\033[1m'

echoh1() {
  echo -e "${BLUE}${BOLD}$1${RESET}"
}

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONFIG="$SCRIPT_DIR/config.yaml"
SCHEMA="$SCRIPT_DIR/schema.yaml"
MANIFEST="$SCRIPT_DIR/github-manifest.generated.env"
CONFIG_TOOL="python3 $SCRIPT_DIR/libraries/config_tool.py"


echoh1 ""
echoh1 "  ___                   _____ ____  _____ "
echoh1 " / _ \ _ __   ___ _ __ |_   _|  _ \| ____|"
echoh1 "| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  "
echoh1 "| |_| | |_) |  __/ | | | | | |  _ <| |___ "
echoh1 " \___/| .__/ \___|_| |_| |_| |_| \_\_____|"
echoh1 "      |_|"
echoh1 "      -- config bootstrap tool --         "
echoh1 ""

echoh1 "> Validating config"
echo ""

$CONFIG_TOOL validate --config "$CONFIG" --schema "$SCHEMA"

echo ""
echoh1 "> Generating manifest"
echo ""

$CONFIG_TOOL generate --config "$CONFIG" --output "$MANIFEST"

echo ""
echoh1 "> Creating Azure service principal (OIDC) for GitHub"
echo ""

# shellcheck disable=SC1090
source "$MANIFEST"

SP_OUTPUT=$("$SCRIPT_DIR"/libraries/create-azure-sp-for-github.sh \
    --name "sp-${OPENTREID}-github-${GITHUB_ENV}" \
    --repo "$GITHUB_OWNER/$GITHUB_REPO" \
    --environment "$GITHUB_ENV" \
    --subscription "$AZURE_SUBSCRIPTION_ID" \
    --role "Owner")

echo "$SP_OUTPUT"

AZURE_SP_CLIENT_ID=$(echo "$SP_OUTPUT" | grep '^CLIENT_ID=' | cut -d'=' -f2-)

echo ""
echoh1 "> Writing values back to ${CONFIG}"
echo ""

if [[ -n "$AZURE_SP_CLIENT_ID" ]]; then
    $CONFIG_TOOL set \
        --config "$CONFIG" \
        --key    auto_generated.azure_sp_client_id_github \
        --value  "$AZURE_SP_CLIENT_ID"

    $CONFIG_TOOL generate --config "$CONFIG" --output "$MANIFEST"
fi

PUSH_CMD="$SCRIPT_DIR/libraries/push-gh-secrets.sh push --manifest $MANIFEST --repo ${GITHUB_OWNER}/${GITHUB_REPO} --env ${GITHUB_ENV}"

echo ""
echoh1 "> Push secrets to GitHub?"
echo ""
echo "  Repo:        ${GITHUB_OWNER}/${GITHUB_REPO}"
echo "  Environment: ${GITHUB_ENV}"
echo ""
read -r -p "  Would you like to upload secrets and variables to GitHub now? [y/N] " REPLY
echo ""

if [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]; then
    echoh1 "> Pushing secrets to GitHub"
    echo ""
    $PUSH_CMD
else
    echoh1 "> Skipped. To push secrets manually, run:"
    echo ""
    echo "  $PUSH_CMD"
fi

echo ""
echoh1 "> Done"
echo ""
