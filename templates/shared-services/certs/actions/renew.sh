#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/az.sh

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  echo "> Fetch outputs"

  tofu::tofu_outputs

  local FQDN
  local APPLICATION_GATEWAY_NAME
  local STORAGE_ACCOUNT_NAME
  local RESOURCE_GROUP_NAME
  local KEYVAULT_NAME
  local PASSWORD_NAME

  FQDN=$(tofu::get_output_var "fqdn")
  APPLICATION_GATEWAY_NAME=$(tofu::get_output_var "application_gateway_name")
  STORAGE_ACCOUNT_NAME=$(tofu::get_output_var "storage_account_name")
  RESOURCE_GROUP_NAME=$(tofu::get_output_var "resource_group_name")
  KEYVAULT_NAME=$(tofu::get_output_var "keyvault_name")
  CERT_NAME=$(tofu::get_output_var "cert_name")
  PASSWORD_NAME=$(tofu::get_output_var "password_name")

  echo "> Log in to Azure"
  az::login

  echo "> Start application gateway"
  az::run network application-gateway start \
    --resource-group "${RESOURCE_GROUP_NAME}" \
    --name "${APPLICATION_GATEWAY_NAME}"

  echo "> Generate certificate"
  local SCRIPT_DIR
  SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

  "${SCRIPT_DIR}/../scripts/letsencrypt.sh" \
    --fqdn "${FQDN}" \
    --application-gateway-name "${APPLICATION_GATEWAY_NAME}" \
    --storage-account-name "${STORAGE_ACCOUNT_NAME}" \
    --resource-group-name "${RESOURCE_GROUP_NAME}" \
    --keyvault-name "${KEYVAULT_NAME}" \
    --cert-name "${CERT_NAME}" \
    --password-name "${PASSWORD_NAME}"

  echo "> Stop application gateway"
  az::run network application-gateway stop \
    --resource-group "${RESOURCE_GROUP_NAME}" \
    --name "${APPLICATION_GATEWAY_NAME}"

}

main "$@"
