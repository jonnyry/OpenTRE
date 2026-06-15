#!/bin/bash

check_subscription() {
  local current
  current=$(az account show --query id --output tsv 2>/dev/null) || {
    echo "error: not logged in to Azure CLI. Run 'az login' first." >&2
    exit 1
  }

  if [[ "${current}" != "${SUBSCRIPTION_ID}" ]]; then
    echo "error: active subscription is ${current}, expected ${SUBSCRIPTION_ID}." >&2
    echo "       Run 'az account set --subscription ${SUBSCRIPTION_ID}' to switch." >&2
    exit 1
  fi

  echobody "Subscription: ${SUBSCRIPTION_ID}"
}
