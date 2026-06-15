#!/bin/bash
# shellcheck source-path=SCRIPTDIR

AZURE_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${AZURE_SCRIPT_DIR}/logging.sh"

az_run() {
  local QUIET=false
  [[ "${1:-}" == "--quiet" ]] && QUIET=true && shift
  echorun "az $*"
  if [[ "${QUIET}" == "true" ]]; then
    az "$@" &>/dev/null
  else
    az "$@"
  fi
}

check_subscription() {
  local EXPECTED_SUBSCRIPTION_ID="${1:?check_subscription requires a subscription ID}"

  local ACCOUNT
  ACCOUNT=$(az account show --output json 2>/dev/null) || {
    echo "error: not logged in to Azure CLI. Run 'az login' first." >&2
    exit 1
  }

  local CURRENT
  CURRENT=$(echo "${ACCOUNT}" | jq -r '.id')

  if [[ "${CURRENT}" != "${EXPECTED_SUBSCRIPTION_ID}" ]]; then
    echo "error: active subscription is ${CURRENT}, expected ${EXPECTED_SUBSCRIPTION_ID}." >&2
    echo "       Run 'az account set --subscription ${EXPECTED_SUBSCRIPTION_ID}' to switch." >&2
    exit 1
  fi

  local SUB_NAME TENANT_NAME
  SUB_NAME=$(echo "${ACCOUNT}" | jq -r '.name')
  TENANT_NAME=$(echo "${ACCOUNT}" | jq -r '.tenantDisplayName')

  local LINE1="Tenant:       ${TENANT_NAME}"
  local LINE2="Subscription: ${SUB_NAME} (${EXPECTED_SUBSCRIPTION_ID})"
  local WIDTH=$(( ${#LINE1} > ${#LINE2} ? ${#LINE1} : ${#LINE2} ))
  local INNER=$((WIDTH + 4))

  local TITLE="─ Logged into Azure with "
  local TOP="${TITLE}"
  local BOT="" i
  for ((i=${#TITLE}; i < INNER; i++)); do TOP="${TOP}─"; done
  for ((i=0; i < INNER; i++)); do BOT="${BOT}─"; done

  echo ""
  echo "  ┌${TOP}┐"
  printf "  │  %-*s  │\n" "${WIDTH}" "${LINE1}"
  printf "  │  %-*s  │\n" "${WIDTH}" "${LINE2}"
  echo "  └${BOT}┘"
}
