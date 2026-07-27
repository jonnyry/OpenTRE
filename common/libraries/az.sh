#!/bin/bash

function az::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(az::get_script_dir)/log.sh"

function az::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "az $*" >&2
  fi

  az "$@"
}

function az::determine_acr_fqdn() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  local ACR_DOMAIN_SUFFIX
  ACR_DOMAIN_SUFFIX=$(az::run cloud show --query suffixes.acrLoginServerEndpoint --output tsv)
  echo "${ACR_NAME,,}${ACR_DOMAIN_SUFFIX}"
}

function az::acr_login() {
  local ACR_NAME="${1:?ACR_NAME not set}"

  az::run acr login --name "${ACR_NAME}"
}

function az::check_subscription() {
  local EXPECTED_SUBSCRIPTION_ID="${1:?check_subscription requires a subscription ID}"

  local ACCOUNT
  ACCOUNT=$(az account show --output json 2>/dev/null) || {
    log::error "Error: not logged in to Azure CLI. Run 'az login' first." >&2
    exit 1
  }

  local CURRENT
  CURRENT=$(echo "${ACCOUNT}" | jq -r '.id')

  if [[ "${CURRENT}" != "${EXPECTED_SUBSCRIPTION_ID}" ]]; then
    log::error "Error: active subscription is ${CURRENT}, expected ${EXPECTED_SUBSCRIPTION_ID}." >&2
    echo "       Run 'az account set --subscription ${EXPECTED_SUBSCRIPTION_ID}' to switch." >&2
    exit 1
  fi

  local SUBSCRIPTION_NAME
  local TENANT_NAME
  SUBSCRIPTION_NAME=$(echo "${ACCOUNT}" | jq -r '.name // ""')
  TENANT_NAME=$(echo "${ACCOUNT}" | jq -r '.tenantDisplayName // ""')
  TENANT_ID=$(echo "${ACCOUNT}" | jq -r '.tenantId // ""')

  az::print_banner "${EXPECTED_SUBSCRIPTION_ID}" "${SUBSCRIPTION_NAME}" "${TENANT_ID}" "${TENANT_NAME}"
}

function az::print_banner() {
  local SUBSCRIPTION_ID="${1:?SUBSCRIPTION_ID not found}"
  local SUBSCRIPTION_NAME="${2:?SUBSCRIPTION_NAME not found}"
  local TENANT_ID="${3:?TENANT_ID not found}"
  local TENANT_NAME="${4-}"

  local LINE1="Tenant:       ${TENANT_NAME} (${TENANT_ID})"
  local LINE2="Subscription: ${SUBSCRIPTION_NAME} (${SUBSCRIPTION_ID})"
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
