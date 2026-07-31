#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# azure-assign-role.sh
#
# Assigns an Azure RBAC role to a principal (idempotent).
#
# Usage:
#   ./azure-assign-role.sh [OPTIONS]
#
# Required:
#   --assignee      Service principal app/client ID
#   --role          RBAC role name (e.g. "Owner", "Storage Blob Data Contributor")
#   --subscription  Azure subscription ID
#
# Optional:
#   --resource-group  Resource group to scope the assignment to
#                     (omit for subscription scope)
#   --help            Show this help message
# ---------------------------------------------------------------------------

ASSIGNEE=""
ROLE=""
SUBSCRIPTION=""
RESOURCE_GROUP=""

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

main() {
    require_cmd az

    parse_args "$@"
    validate_args

    local scope
    if [[ -n "$RESOURCE_GROUP" ]]; then
        scope="/subscriptions/${SUBSCRIPTION}/resourceGroups/${RESOURCE_GROUP}"
    else
        scope="/subscriptions/${SUBSCRIPTION}"
    fi

    local existing
    existing=$(az role assignment list \
        --assignee "$ASSIGNEE" \
        --role "$ROLE" \
        --scope "$scope" \
        --query "[0].id" -o tsv)

    if [[ -n "$existing" ]]; then
        log "Role '$ROLE' already assigned at scope: $scope — skipping."
        return
    fi

    log "Assigning role '$ROLE' at scope: $scope"

    az role assignment create \
        --assignee "$ASSIGNEE" \
        --role "$ROLE" \
        --scope "$scope" \
        --output none

    log "Role assigned."
}

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

usage() {
    awk '/^# -{3}/{n++; if(n==2){exit}; next} n==1{print}' "$0" | sed 's/^# \{0,2\}//'
    exit 0
}

log()  { echo "[INFO]  $*" >&2; }
die()  { echo "[ERROR] $*" >&2; exit 1; }

require_cmd() {
    command -v "$1" &>/dev/null || die "'$1' is required but not installed."
}

parse_args() {
    [[ $# -eq 0 ]] && usage

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --assignee)       ASSIGNEE="$2";       shift 2 ;;
            --role)           ROLE="$2";           shift 2 ;;
            --subscription)   SUBSCRIPTION="$2";   shift 2 ;;
            --resource-group) RESOURCE_GROUP="$2"; shift 2 ;;
            --help)           usage ;;
            *) die "Unknown argument: $1. Run with --help for usage." ;;
        esac
    done
}

validate_args() {
    [[ -z "$ASSIGNEE" ]]     && die "--assignee is required."
    [[ -z "$ROLE" ]]         && die "--role is required."
    [[ -z "$SUBSCRIPTION" ]] && die "--subscription is required."
    return 0
}

main "$@"
