#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# create-azure-sp-for-github.sh
#
# Creates an Azure App Registration with federated credentials for GitHub
# Actions OIDC authentication, scoped to a specific GitHub environment.
#
# Usage:
#   ./create-azure-sp-for-github.sh [OPTIONS]
#
# Required:
#   --repo              GitHub repo in org/repo format (e.g. myorg/myrepo)
#   --environment       GitHub environment name (e.g. production)
#   --name              App registration display name
#
# Optional:
#   --subscription      Azure subscription ID (defaults to current)
#   --role              RBAC role to assign to the service principal (e.g. Contributor)
#   --resource-group    Resource group to scope the role assignment to
#                       (required if --role is specified; omit for subscription scope)
#   --help              Show this help message
# ---------------------------------------------------------------------------

REPO=""
ENVIRONMENT=""
APP_NAME=""
SUBSCRIPTION=""
ROLE=""
RESOURCE_GROUP=""

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

main() {
    require_cmd az
    require_cmd jq

    parse_args "$@"
    validate_args

    log "Checking Azure CLI login status..."
    az account show --output none 2>/dev/null || die "Not logged in to Azure. Run 'az login' first."

    resolve_subscription
    create_app_registration
    create_service_principal
    create_federated_credential
    assign_role
    echo "CLIENT_ID=${APP_ID}"
}

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

usage() {
    awk '/^# -{3}/{n++; if(n==2){exit}; next} n==1{print}' "$0" | sed 's/^# \{0,2\}//'
    exit 0
}

log()  { echo "[INFO]  $*" >&2; }
warn() { echo "[WARN]  $*" >&2; }
die()  { echo "[ERROR] $*" >&2; exit 1; }

require_cmd() {
    command -v "$1" &>/dev/null || die "'$1' is required but not installed."
}

parse_args() {
    [[ $# -eq 0 ]] && usage

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --repo)            REPO="$2";           shift 2 ;;
            --environment)     ENVIRONMENT="$2";    shift 2 ;;
            --name)            APP_NAME="$2";       shift 2 ;;
            --subscription)    SUBSCRIPTION="$2";   shift 2 ;;
            --role)            ROLE="$2";           shift 2 ;;
            --resource-group)  RESOURCE_GROUP="$2"; shift 2 ;;
            --help)            usage ;;
            *) die "Unknown argument: $1. Run with --help for usage." ;;
        esac
    done
}

validate_args() {
    [[ -z "$REPO" ]]        && die "--repo is required."
    [[ -z "$ENVIRONMENT" ]] && die "--environment is required."
    [[ -z "$APP_NAME" ]]    && die "--name is required."

    if [[ ! "$REPO" =~ ^[^/]+/[^/]+$ ]]; then
        die "--repo must be in 'org/repo' format (e.g. myorg/myrepo)."
    fi

    if [[ -n "$ROLE" ]]; then
        log "RBAC role '$ROLE' will be assigned at ${RESOURCE_GROUP:+resource-group }${RESOURCE_GROUP:-subscription} scope."
    fi
}

# ---------------------------------------------------------------------------
# azure operations
# ---------------------------------------------------------------------------

resolve_subscription() {
    if [[ -z "$SUBSCRIPTION" ]]; then
        SUBSCRIPTION=$(az account show --query id -o tsv)
        log "Using current subscription: $SUBSCRIPTION"
    else
        az account set --subscription "$SUBSCRIPTION"
        log "Set subscription to: $SUBSCRIPTION"
    fi
}

create_app_registration() {
    local existing
    existing=$(az ad app list --display-name "$APP_NAME" --query "[0].appId" -o tsv 2>/dev/null)

    if [[ -n "$existing" ]]; then
        APP_ID="$existing"
        log "App registration already exists — reusing App (client) ID: $APP_ID"
        return
    fi

    log "Creating app registration: $APP_NAME"

    APP_ID=$(az ad app create \
        --display-name "$APP_NAME" \
        --sign-in-audience AzureADMyOrg \
        --query appId \
        -o tsv)

    log "App registration created — App (client) ID: $APP_ID"
}

create_service_principal() {
    local existing
    existing=$(az ad sp show --id "$APP_ID" --query id -o tsv 2>/dev/null) || true

    if [[ -n "$existing" ]]; then
        SP_OBJECT_ID="$existing"
        log "Service principal already exists — Object ID: $SP_OBJECT_ID"
        return
    fi

    log "Creating service principal for app: $APP_ID"

    SP_OBJECT_ID=$(az ad sp create \
        --id "$APP_ID" \
        --query id \
        -o tsv)

    log "Service principal created — Object ID: $SP_OBJECT_ID"
}

create_federated_credential() {
    local subject="repo:${REPO}:environment:${ENVIRONMENT}"
    local cred_name="${APP_NAME}-github-${ENVIRONMENT}"
    # credential names must be alphanumeric + hyphens only
    cred_name=$(echo "$cred_name" | tr -cs '[:alnum:]-' '-' | sed 's/-*$//')

    local existing
    existing=$(az ad app federated-credential list --id "$APP_ID" \
        --query "[?name=='${cred_name}'].name" -o tsv 2>/dev/null)

    if [[ -n "$existing" ]]; then
        log "Federated credential '$cred_name' already exists — skipping."
        return
    fi

    log "Creating federated credential"
    log "  Subject : $subject"
    log "  Name    : $cred_name"

    az ad app federated-credential create \
        --id "$APP_ID" \
        --parameters "{
            \"name\": \"${cred_name}\",
            \"issuer\": \"https://token.actions.githubusercontent.com\",
            \"subject\": \"${subject}\",
            \"description\": \"GitHub Actions OIDC for ${REPO} environment ${ENVIRONMENT}\",
            \"audiences\": [\"api://AzureADTokenExchange\"]
        }" \
        --output none

    log "Federated credential created."
}

assign_role() {
    [[ -z "$ROLE" ]] && return

    local scope
    if [[ -n "$RESOURCE_GROUP" ]]; then
        scope="/subscriptions/${SUBSCRIPTION}/resourceGroups/${RESOURCE_GROUP}"
    else
        scope="/subscriptions/${SUBSCRIPTION}"
    fi

    local existing
    existing=$(az role assignment list \
        --assignee "$APP_ID" \
        --role "$ROLE" \
        --scope "$scope" \
        --query "[0].id" -o tsv 2>/dev/null)

    if [[ -n "$existing" ]]; then
        log "Role assignment '$ROLE' already exists at scope: $scope — skipping."
        return
    fi

    log "Assigning role '$ROLE' to service principal at scope: $scope"

    az role assignment create \
        --assignee "$APP_ID" \
        --role "$ROLE" \
        --scope "$scope" \
        --output none

    log "Role assignment complete."
}

main "$@"
