#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# letsencrypt.sh
#
# Manages Let's Encrypt certificates for the OpenTRE environment.
# Handles certificate requests, renewals, and updates to Azure resources.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../../libraries/az.sh"
source "${SCRIPT_DIR}/../../libraries/bash.sh"
source "${SCRIPT_DIR}/../../libraries/az-kv-add-network-exception.sh"
source "${SCRIPT_DIR}/../../libraries/az-sa-add-network-exception.sh"
source "${SCRIPT_DIR}/../../libraries/log.sh"
source "${SCRIPT_DIR}/../../libraries/manifest.sh"
source "${SCRIPT_DIR}/../../libraries/opentre.sh"

function main() {

  log::banner "letsencrypt.sh"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "OPENTREID" \
    "AZURE_LOCATION" \
    "AZURE_SUBSCRIPTION_ID" \
    "CORE_RESOURCE_GROUP_NAME" \
    "CORE_KEYVAULT_NAME" \
    "CORE_APP_GATEWAY_NAME" \
    "WEB_STORAGE_ACCOUNT_NAME" \
    "CUSTOM_DOMAIN"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  local WEB_STORAGE_CONTAINER_NAME
  WEB_STORAGE_CONTAINER_NAME=$(opentre::get_web_storage_container_name)

  log::h1 "Add storage account network exception"
  kv::add_network_exception "${CORE_KEYVAULT_NAME}"

  log::h1 "Add key vault network exception"
  sa::add_network_exception "${WEB_STORAGE_ACCOUNT_NAME}"

  local CERT_FQDN
  CERT_FQDN=$(opentre::get_tre_fqdn "${OPENTREID}" "${AZURE_LOCATION}")
  if [[ -n "$CUSTOM_DOMAIN" ]]; then
    CERT_FQDN="$CUSTOM_DOMAIN"
  fi

  local TMP_DIR
  TMP_DIR=$(mktemp -d)
  bash::add_exit_trap "rm -rf '${TMP_DIR}'"

  log::h1 "Checking for index.html file in storage account"
  ensure_app_gateway_is_healthy "${WEB_STORAGE_ACCOUNT_NAME}" "${WEB_STORAGE_CONTAINER_NAME}" "${TMP_DIR}"

  log::h1 "Requesting certificate for $CERT_FQDN"

  local LETSENCRYPT_DIR="${TMP_DIR}/letsencrypt"
  mkdir -p "${LETSENCRYPT_DIR}/logs"

  LE_SERVER="https://acme-v02.api.letsencrypt.org/directory" # production
  # "https://acme-staging-v02.api.letsencrypt.org/directory" # staging

  certbot certonly \
      --config-dir "${LETSENCRYPT_DIR}" \
      --work-dir "${LETSENCRYPT_DIR}" \
      --logs-dir "${LETSENCRYPT_DIR}"/logs \
      --manual \
      --preferred-challenges=http \
      --manual-auth-hook "${SCRIPT_DIR}/auth-hook.sh '${WEB_STORAGE_ACCOUNT_NAME}' '${WEB_STORAGE_CONTAINER_NAME}' '${TMP_DIR}'" \
      --manual-cleanup-hook "${SCRIPT_DIR}"/cleanup-hook.sh \
      --domain "$CERT_FQDN" \
      --non-interactive \
      --agree-tos \
      --register-unsafely-without-email \
      --server "${LE_SERVER}"

  local CERT_DIR="${LETSENCRYPT_DIR}/live/$CERT_FQDN"

  log::h1 "Uploading certificate to key vault"
  local SECRET_ID
  SECRET_ID=$(upload_to_keyvault "${CERT_DIR}" "${CORE_KEYVAULT_NAME}")

  log::h1 "Uploading certificate to application gateway"
  upload_to_application_gateway "${CORE_RESOURCE_GROUP_NAME}" "${CORE_APP_GATEWAY_NAME}" "${SECRET_ID}"

  log::h1 "Done"
}

function upload_to_keyvault() {
  local CERT_DIR="${1:?CERT_DIR is required}"
  local KEYVAULT="${2:?KEYVAULT is required}"

  local CERT_PASSWORD
  CERT_PASSWORD=$(openssl rand -base64 30)

  log::body "Exporting certificate as PKCS#12" >&2
  (openssl pkcs12 -export \
      -inkey "${CERT_DIR}/privkey.pem" \
      -in "${CERT_DIR}/fullchain.pem" \
      -out "${CERT_DIR}/aci.pfx" \
      -passout "pass:${CERT_PASSWORD}")

  log::body "Importing certificate into key vault ${KEYVAULT}" >&2
  local SECRET_ID
  SECRET_ID=$(az keyvault certificate import \
      --output json \
      --vault-name "${KEYVAULT}" \
      --name 'letsencrypt' \
      --file "${CERT_DIR}/aci.pfx" \
      --password "${CERT_PASSWORD}" \
      | jq -r '.sid')

  log::body "Imported certificate secret: ${SECRET_ID}" >&2
  echo "$SECRET_ID"
}

function upload_to_application_gateway() {
  local RESOURCE_GROUP_NAME="${1:?RESOURCE_GROUP_NAME is required}"
  local APPLICATION_GATEWAY="${2:?APPLICATION_GATEWAY is required}"
  local SECRET_ID="${3:?SECRET_ID is required}"

  az network application-gateway ssl-cert update \
      --resource-group "${RESOURCE_GROUP_NAME}" \
      --gateway-name "${APPLICATION_GATEWAY}" \
      --name 'cert-primary' \
      --key-vault-secret-id "${SECRET_ID}"
}

function ensure_app_gateway_is_healthy() {
  local WEB_STORAGE_ACCOUNT_NAME="${1:?WEB_STORAGE_ACCOUNT_NAME is required}"
  local WEB_STORAGE_CONTAINER_NAME="${2:?WEB_STORAGE_CONTAINER_NAME is required}"
  local TMP_DIR="${3:?TMP_DIR is required}"

  local INDEX_FILENAME="index.html"
  local INDEX_FILE="${TMP_DIR}/${INDEX_FILENAME}"
  echo '<!DOCTYPE html><html lang="en" xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="utf-8"/><title></title></head><body></body></html>' > "${INDEX_FILE}"

  indexExists=$(az storage blob list \
      --output json \
      --account-name "${WEB_STORAGE_ACCOUNT_NAME}" \
      --auth-mode login \
      --container-name "${WEB_STORAGE_CONTAINER_NAME}" \
      --query "[?name=='${INDEX_FILENAME}'].name" \
      | jq 'length')

  if [[ ${indexExists} -lt 1 ]]; then
      echo "Uploading index.html file"

      az storage blob upload \
          --account-name "${WEB_STORAGE_ACCOUNT_NAME}" \
          --auth-mode login \
          --container-name "${WEB_STORAGE_CONTAINER_NAME}" \
          --file "${INDEX_FILE}" \
          --name "${INDEX_FILENAME}" \
          --no-progress \
          --only-show-errors

      echo "Waiting 30s for health probe"
      sleep 30s
  else
      echo "index.html already present"
  fi
}

main "$@"
