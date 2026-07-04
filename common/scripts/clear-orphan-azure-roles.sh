#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# ---------------------------------------------------------------------------
# clear-orphan-azure-roles.sh
#
# Finds orphaned Azure RBAC role assignments within a subscription — i.e.
# assignments whose principal (user/group/service principal/managed identity)
# has been deleted, or whose target resource/resource group has been deleted.
# Lists them and prompts before deleting anything.
#
# Requires: az CLI (logged in), jq
# Checking whether a principal still exists calls Microsoft Graph
# (via `az rest`), so the signed-in identity needs directory read access
# (e.g. Directory.Read.All, or the built-in Directory Readers role).
#
# Usage:
#   ./clear-orphan-azure.roles.sh --subscription <SUBSCRIPTION_ID_OR_NAME>
#
# Required:
#   --subscription  Azure subscription ID or name
#
# Optional:
#   --help  Show this help message
# ---------------------------------------------------------------------------

SUBSCRIPTION=""
SUBSCRIPTION_ID=""

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

function main() {
  require_cmd az
  require_cmd jq

  parse_args "$@"
  validate_args

  SUBSCRIPTION_ID=$(az account show --subscription "$SUBSCRIPTION" --query id -o tsv 2>/dev/null) \
    || die "Subscription not found or not accessible: $SUBSCRIPTION"

  log "Fetching role assignments for subscription: $SUBSCRIPTION_ID"

  local assignments
  assignments=$(az role assignment list \
    --subscription "$SUBSCRIPTION_ID" \
    --all \
    --query "[?starts_with(scope, '/subscriptions/${SUBSCRIPTION_ID}')]" \
    -o json)

  local total
  total=$(echo "$assignments" | jq 'length')
  log "Checking $total role assignment(s)..."

  local orphans="[]"
  local checked=0
  while IFS= read -r assignment; do
    checked=$((checked + 1))
    printf '\r  %d/%d' "$checked" "$total" >&2

    local principal_id
    local scope reason
    principal_id=$(echo "$assignment" | jq -r '.principalId')
    scope=$(echo "$assignment" | jq -r '.scope')
    reason=""

    if [[ -n "$principal_id" && "$principal_id" != "null" ]] && ! principal_exists "$principal_id"; then
      reason="deleted identity"
    elif ! resource_exists "$scope"; then
      reason="deleted resource"
    fi

    if [[ -n "$reason" ]]; then
      orphans=$(echo "$orphans" | jq --argjson a "$assignment" --arg r "$reason" '. + [$a + {reason: $r}]')
    fi
  done < <(echo "$assignments" | jq -c '.[]')
  echo "" >&2

  local orphan_count
  orphan_count=$(echo "$orphans" | jq 'length')

  if [[ "$orphan_count" -eq 0 ]]; then
    log "No orphaned role assignments found."
    return
  fi

  print_table "$orphans"
  prompt_delete "$orphans"
}

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

function usage() {
  awk '/^# ---/{n++; if(n==2){exit}; next} n==1{print}' "$0" | sed 's/^# \{0,2\}//'
  exit 0
}

function log()  { echo "[INFO]  $*" >&2; }
function die()  { echo "[ERROR] $*" >&2; exit 1; }

function require_cmd() {
  command -v "$1" &>/dev/null || die "'$1' is required but not installed."
}

function parse_args() {
  [[ $# -eq 0 ]] && usage

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --subscription) SUBSCRIPTION="$2"; shift 2 ;;
      --help)         usage ;;
      *) die "Unknown argument: $1. Run with --help for usage." ;;
    esac
  done
}

function validate_args() {
  [[ -z "$SUBSCRIPTION" ]] && die "--subscription is required."
  return 0
}

# Caches so repeated principals/scopes across many role assignments are
# only ever looked up once.
declare -A PRINCIPAL_CACHE=()
declare -A RESOURCE_CACHE=()
declare -A GROUP_CACHE=()

# Returns 0 if the principal (user/group/SP/managed identity) still exists.
function principal_exists() {
  local principal_id="$1"

  if [[ -v "PRINCIPAL_CACHE[$principal_id]" ]]; then
    [[ "${PRINCIPAL_CACHE[$principal_id]}" == 0 ]]
    return
  fi

  az rest --method GET \
    --url "https://graph.microsoft.com/v1.0/directoryObjects/${principal_id}" \
    &>/dev/null
  local result=$?
  PRINCIPAL_CACHE["$principal_id"]="$result"
  return "$result"
}

# Returns 0 if the scope's target (subscription/resource group/resource) still exists.
function resource_exists() {
  local scope="$1"

  if [[ "$scope" =~ ^/subscriptions/[^/]+$ ]]; then
    return 0
  fi

  if [[ -v "RESOURCE_CACHE[$scope]" ]]; then
    [[ "${RESOURCE_CACHE[$scope]}" == 0 ]]
    return
  fi

  local result
  if [[ "$scope" =~ ^/subscriptions/[^/]+/resourceGroups/([^/]+)$ ]]; then
    group_exists "${BASH_REMATCH[1]}"
    result=$?
  elif [[ "$scope" =~ ^(/subscriptions/[^/]+/resourceGroups/[^/]+)/ ]]; then
    # A resource nested under a resource group can't exist if the group
    # doesn't, so reuse that (also cached) check before hitting the API.
    if ! group_exists "$(basename "${BASH_REMATCH[1]}")"; then
      result=1
    else
      az resource show --ids "$scope" --subscription "$SUBSCRIPTION_ID" &>/dev/null
      result=$?
    fi
  else
    az resource show --ids "$scope" --subscription "$SUBSCRIPTION_ID" &>/dev/null
    result=$?
  fi

  RESOURCE_CACHE["$scope"]="$result"
  return "$result"
}

# Returns 0 if the named resource group still exists. Cached separately since
# many differently-scoped assignments share the same parent group.
function group_exists() {
  local group_name="$1"

  if [[ -v "GROUP_CACHE[$group_name]" ]]; then
    [[ "${GROUP_CACHE[$group_name]}" == 0 ]]
    return
  fi

  az group show --name "$group_name" --subscription "$SUBSCRIPTION_ID" &>/dev/null
  local result=$?
  GROUP_CACHE["$group_name"]="$result"
  return "$result"
}

function print_table() {
  local orphans="$1"
  echo ""
  echo "Orphaned role assignments:"
  echo ""
  printf '  %-4s %-16s %-28s %-38s %s\n' "#" "Reason" "Role" "Principal ID" "Scope"
  echo "$orphans" | jq -r '.[] | [.reason, .roleDefinitionName, .principalId, .scope] | @tsv' \
    | awk -F'\t' '{printf "  %-4s %-16s %-28s %-38s %s\n", NR, $1, $2, $3, $4}'
  echo ""
}

function prompt_delete() {
  local orphans="$1"

  echo "Enter numbers to delete (e.g. 1,3,4), 'all', or press Enter to cancel:"
  read -rp "> " selection

  if [[ -z "$selection" ]]; then
    log "No changes made. Exiting."
    return
  fi

  local ids
  if [[ "$selection" == "all" ]]; then
    ids=$(echo "$orphans" | jq -r '.[].id')
  else
    ids=$(echo "$selection" | tr ',' ' ' | tr -s ' ' '\n' | while IFS= read -r n; do
      [[ -z "$n" ]] && continue
      echo "$orphans" | jq -r --argjson i "$((n - 1))" '.[$i].id // empty'
    done)
  fi

  if [[ -z "$ids" ]]; then
    log "Nothing selected. Exiting."
    return
  fi

  echo ""
  echo "About to delete:"
  echo "$ids"
  echo ""
  read -rp "Confirm deletion? [y/N] " confirm
  [[ "$confirm" =~ ^[Yy]$ ]] || { log "Cancelled."; return; }

  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    log "Deleting: $id"
    az role assignment delete --ids "$id" || log "Failed to delete: $id"
  done <<< "$ids"

  log "Done."
}

main "$@"
