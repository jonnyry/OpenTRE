#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# push-gh-secrets.sh
#
# Pushes or clears GitHub Actions environment variables and secrets.
# Reads sections from manifest.generated.env — no key names are hardcoded here.
#
# Requires: gh CLI, authenticated with repo access.
#
# Usage:
#   push-gh-secrets.sh push  --manifest <path> --repo <owner/repo> --env <env>
#   push-gh-secrets.sh clear --repo <owner/repo> --env <env>
#
# Expected manifest format (for push):
#
#   # --- internal ---
#   GITHUB_OWNER=myorg
#   GITHUB_REPO=myrepo
#   GITHUB_ENV=dev
#
#   # --- github_vars ---
#   OPENTREID=opentre
#   AZ_LOCATION=uksouth
#   ...
#
#   # --- github_secrets ---
#   AZ_TENANT=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
#   AZ_SUBSCRIPTION=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
#   ...
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Args
# ---------------------------------------------------------------------------

COMMAND=""
MANIFEST=""
REPO=""
ENV=""

if [[ $# -gt 0 ]]; then
  COMMAND="$1"
  shift
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --manifest) MANIFEST="$2"; shift 2 ;;
    --repo)     REPO="$2";     shift 2 ;;
    --env)      ENV="$2";      shift 2 ;;
    *) echo "ERROR: Unknown argument: $1"; exit 1 ;;
  esac
done

usage() {
  echo "Usage:"
  echo "  push-gh-secrets.sh push  --manifest <path> --repo <owner/repo> --env <env>"
  echo "  push-gh-secrets.sh clear --repo <owner/repo> --env <env>"
  exit 1
}

if [[ "$COMMAND" != "push" && "$COMMAND" != "clear" ]]; then
  echo "ERROR: Command must be 'push' or 'clear'."
  usage
fi

if [[ -z "$REPO" || -z "$ENV" ]]; then
  echo "ERROR: --repo and --env are required."
  usage
fi

if [[ "$COMMAND" == "push" ]]; then
  if [[ -z "$MANIFEST" ]]; then
    echo "ERROR: --manifest is required for push."
    usage
  fi

  if [[ ! -f "$MANIFEST" ]]; then
    echo "ERROR: $MANIFEST not found."
    exit 1
  fi

  # shellcheck source=/dev/null
  source "$MANIFEST"
fi

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

main() {
  echo ""
  echo "GitHub secrets"
  echo "=============="
  echo ""

  check_gh_login
  check_environment_exists

  echo "  Repo        : $REPO"
  echo "  Environment : $ENV"
  echo ""

  case "$COMMAND" in
    push)  cmd_push  ;;
    clear) cmd_clear ;;
  esac
}

cmd_push() {
  prompt_clear_if_populated

  echo "--- Pushing variables ---"
  push_section "github_vars" set_var
  echo ""

  echo "--- Pushing secrets ---"
  push_section "github_secrets" set_secret
  echo ""

  echo "Push complete."
  echo ""
}

prompt_clear_if_populated() {
  local VARS SECRETS
  VARS=$(gh api "repos/$REPO/environments/$ENV/variables" --jq '.variables[].name' 2>/dev/null || true)
  SECRETS=$(gh api "repos/$REPO/environments/$ENV/secrets" --jq '.secrets[].name' 2>/dev/null || true)

  if [[ -z "$VARS" && -z "$SECRETS" ]]; then
    return
  fi

  echo "  Existing values found in '$ENV':"
  [[ -n "$VARS" ]]    && while IFS= read -r line; do echo "    var:    $line"; done <<< "$VARS"
  [[ -n "$SECRETS" ]] && while IFS= read -r line; do echo "    secret: $line"; done <<< "$SECRETS"
  echo ""
  read -r -p "  Clear existing variables and secrets before pushing? [y/N] " REPLY
  echo ""

  if [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]; then
    cmd_clear
  fi
}

cmd_clear() {
  echo "--- Clearing variables ---"
  clear_variables
  echo ""

  echo "--- Clearing secrets ---"
  clear_secrets
  echo ""

  echo "Clear complete."
  echo ""
}

# ---------------------------------------------------------------------------
# Functions
# ---------------------------------------------------------------------------

check_gh_login() {
  if ! gh auth status &>/dev/null; then
    echo "ERROR: Not logged in to GitHub. Run 'gh auth login' first."
    exit 1
  fi
}

check_environment_exists() {
  if gh api "repos/$REPO/environments/$ENV" &>/dev/null; then
    return
  fi

  echo "  GitHub environment '$ENV' does not exist in $REPO."
  echo ""
  read -r -p "  Create it now? [y/N] " REPLY
  echo ""

  if [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]; then
    gh api --method PUT "repos/$REPO/environments/$ENV" --silent
    echo "  Environment '$ENV' created."
    echo ""
  else
    echo "ERROR: Cannot push without an environment. Create it at:"
    echo "       https://github.com/$REPO/settings/environments"
    exit 1
  fi
}

# Reads key=value lines from a named section in the manifest and calls
# a handler function for each one.
#
# Usage: push_section "section name" handler_fn
push_section() {
  local SECTION=$1
  local HANDLER=$2
  local IN_SECTION=0

  while IFS= read -r line; do
    if [[ "$line" == "# --- ${SECTION} ---" ]]; then
      IN_SECTION=1
      continue
    fi

    # Stop at the next section header
    if [[ "$line" == "# ---"* ]] && [[ "$IN_SECTION" -eq 1 ]]; then
      break
    fi

    [[ "$IN_SECTION" -eq 0 ]] && continue
    [[ -z "$line" || "$line" == "#"* ]] && continue

    local KEY VALUE
    KEY="${line%%=*}"
    VALUE="${line#*=}"

    "$HANDLER" "$KEY" "$VALUE"
  done < "$MANIFEST"
}

set_var() {
  local KEY=$1
  local VALUE=$2

  if [[ -z "$VALUE" ]]; then
    VALUE=" " # empty variables not allowed
  fi

  echo "  $KEY"
  gh variable set "$KEY" --body "$VALUE" --env "$ENV" --repo "$REPO"
}

set_secret() {
  local KEY=$1
  local VALUE=$2

  if [[ -z "$VALUE" ]]; then
    VALUE=" " # empty secrets not allowed
  fi

  echo "  $KEY"
  gh secret set "$KEY" --body "$VALUE" --env "$ENV" --repo "$REPO"
}

clear_variables() {
  local VARS
  VARS=$(gh api "repos/$REPO/environments/$ENV/variables" --jq '.variables[].name' 2>/dev/null || true)

  if [[ -z "$VARS" ]]; then
    echo "  No variables to clear."
    return
  fi

  while IFS= read -r NAME; do
    echo "  DELETE $NAME"
    gh variable delete "$NAME" --env "$ENV" --repo "$REPO" 2>/dev/null || true
  done <<< "$VARS"
}

clear_secrets() {
  local SECRETS
  SECRETS=$(gh api "repos/$REPO/environments/$ENV/secrets" --jq '.secrets[].name' 2>/dev/null || true)

  if [[ -z "$SECRETS" ]]; then
    echo "  No secrets to clear."
    return
  fi

  while IFS= read -r NAME; do
    echo "  DELETE $NAME"
    gh secret delete "$NAME" --env "$ENV" --repo "$REPO" 2>/dev/null || true
  done <<< "$SECRETS"
}

# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

main
