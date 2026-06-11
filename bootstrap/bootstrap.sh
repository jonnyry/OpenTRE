#!/usr/bin/env bash
#
# bootstrap.sh
#
# Bootstraps the Azure infrastructure and GitHub secrets for this deployment.
#
# config.yaml
#     │
#     ▼
# lib/build_manifest.py  ──► generates manifest.generated.env  (all vars + computed names)
#     │
#     ▼
# lib/az_setup.sh        ──► sources manifest.env, creates RGs/identities/RBAC
#                        ──► appends outputs (client_id etc) to manifest.env
#     │
#     ▼
# lib/gh_secrets.sh      ──► sources manifest.env, pushes everything to GitHub Secrets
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


echoh1 ""
echoh1 "  ___                   _____ ____  _____ "
echoh1 " / _ \ _ __   ___ _ __ |_   _|  _ \| ____|"
echoh1 "| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  "
echoh1 "| |_| | |_) |  __/ | | | | | |  _ <| |___ "
echoh1 " \___/| .__/ \___|_| |_| |_| |_| \_\_____|"
echoh1 "      |_|"
echoh1 "      -- config bootstrap tool --         "
echo ""

echoh1 "> Validating config and generating manifest"
echo ""

python3 "$SCRIPT_DIR/libraries/build_manifest.py" \
    --config   "$SCRIPT_DIR/config.yaml" \
    --schema   "$SCRIPT_DIR/metadata/schema.yaml" \
    --mappings "$SCRIPT_DIR/metadata/manifest_mappings.yaml" \
    --output   "$SCRIPT_DIR/manifest.generated.env"

echo ""
echoh1 "> Setting up Azure resource groups and permissions"
echo ""

"$SCRIPT_DIR"/libraries/az_setup.sh --manifest "$SCRIPT_DIR/manifest.generated.env"

echo ""
echoh1 "> Pushing secrets to GitHub"
echo ""
source "$SCRIPT_DIR/manifest.generated.env"

"$SCRIPT_DIR"/libraries/gh_secrets.sh push \
    --manifest "$SCRIPT_DIR/manifest.generated.env" \
    --repo "${GITHUB_OWNER}/${GITHUB_REPO}" \
    --env "${GITHUB_ENV}"


echo ""
echoh1 "> Done"
echo ""
