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

function az::get_signed_in_user_id() {
  az ad signed-in-user show --query id --output tsv
}

function az::get_signed_in_user_upn() {
  az ad signed-in-user show --query userPrincipalName --output tsv
}

function az::does_user_have_role() {
  local ASSIGNEE="${1:?ASSIGNEE not set}"
  local SCOPE="${2:?SCOPE not set}"
  local ROLE="${3:?ROLE not set}"

  local ASSIGNMENT_ID
  ASSIGNMENT_ID=$(az role assignment list \
    --assignee "$ASSIGNEE" \
    --scope "$SCOPE" \
    --role "$ROLE" \
    --include-inherited \
    --include-groups \
    --query '[].id' \
    --only-show-errors \
    --output tsv)

  [[ -n "$ASSIGNMENT_ID" ]]
}

function az::is_user_in_security_group() {
  local USER_OBJECT_ID="${1:?USER_OBJECT_ID not set}"
  local GROUP_NAME="${2:?GROUP_NAME not set}"

  local GROUP_ID
  GROUP_ID=$(az::run --quiet ad group show --group "$GROUP_NAME" --query id -o tsv 2>/dev/null || true)

  if [[ -z "$GROUP_ID" ]]; then
    echo "Error: Security group not found: $GROUP_NAME" >&2
    exit 1
  fi

  local IS_MEMBER
  IS_MEMBER=$(az::run --quiet ad group member check --group "$GROUP_ID" --member-id "$USER_OBJECT_ID" --query value --output tsv)

 [[ "${IS_MEMBER,,}" == "true" ]]
}

function az::register_resource_provider() {
  local NAMESPACE="${1:?NAMESPACE not set}"

  local MAX_ATTEMPTS=5
  local RETRY_DELAY=5
  local ATTEMPT=1
  local REGISTRATION_STATE
  local LOG_PREFIX="[${NAMESPACE}]"

  while [[ "${ATTEMPT}" -le "${MAX_ATTEMPTS}" ]]; do
    if REGISTRATION_STATE=$(az::get_resource_provider_registration_state "${NAMESPACE}" 2> >(sed "s/^/${LOG_PREFIX} /" >&2)); then

      if [[ "${REGISTRATION_STATE}" == "Registered" ]]; then
        echo "${LOG_PREFIX} already registered"
        return 0
      fi

      echo "${LOG_PREFIX} registering..."

      if az::run --quiet provider register --namespace "${NAMESPACE}" --wait 2> >(sed "s/^/${LOG_PREFIX} /" >&2); then
        echo "${LOG_PREFIX} registration complete"
        return 0
      fi

      echo "${LOG_PREFIX} register call failed"
    else
      echo "${LOG_PREFIX} state check failed"
    fi

    ATTEMPT=$((ATTEMPT + 1))
    [[ "${ATTEMPT}" -le "${MAX_ATTEMPTS}" ]] && sleep "${RETRY_DELAY}"
    echo "${LOG_PREFIX} retrying (${ATTEMPT}/${MAX_ATTEMPTS})..."
  done

  echo "${LOG_PREFIX} giving up after ${MAX_ATTEMPTS} attempts" >&2
  return 1
}

function az::get_resource_provider_registration_state() {
  local NAMESPACE="${1:?NAMESPACE not set}"

  az::run --quiet provider show --namespace "${NAMESPACE}" --query "registrationState" --output tsv
}

function az::register_resource_providers() {
  local NAMESPACES=("$@")
  local NAMESPACE
  local PIDS=()
  local FAILED=0

  if [[ ${#NAMESPACES[@]} -eq 0 ]]; then
    echo "No resource providers supplied" >&2
    return 1
  fi

  for NAMESPACE in "${NAMESPACES[@]}"; do
    az::register_resource_provider "${NAMESPACE}" &
    PIDS+=("$!")
    sleep 1
  done

  for PID in "${PIDS[@]}"; do
    if ! wait "${PID}"; then
      FAILED=1
    fi
  done

  if [[ "${FAILED}" -eq 1 ]]; then
    echo "Error: One or more resource provider registrations failed" >&2
    exit 1
  fi

  return 0
}

function az::register_encryption_at_host_feature() {
  local PROVIDER_NAMESPACE="Microsoft.Compute"
  local FEATURE_NAME="EncryptionAtHost"
  local LOG_PREFIX="[${PROVIDER_NAMESPACE}]"
  local FEATURE_STATUS

  FEATURE_STATUS=$(az feature show --namespace "${PROVIDER_NAMESPACE}" --name "${FEATURE_NAME}" --query properties.state --output tsv 2>/dev/null || echo "NotRegistered")

  if [[ "${FEATURE_STATUS}" != "Registered" ]]; then
    echo "${LOG_PREFIX} Registering ${FEATURE_NAME} feature..."

    az::run --quiet feature register \
      --namespace "${PROVIDER_NAMESPACE}" \
      --name "${FEATURE_NAME}" \
      --output none \
      --only-show-errors \
        2> >(sed "s/^/${LOG_PREFIX} /" >&2)

    echo "${LOG_PREFIX} ${FEATURE_NAME} feature registered"

    az::run --quiet provider register --namespace "${PROVIDER_NAMESPACE}" --wait 2> >(sed "s/^/${LOG_PREFIX} /" >&2)
  else
    echo "${LOG_PREFIX} ${FEATURE_NAME} feature already registered"
  fi
}
