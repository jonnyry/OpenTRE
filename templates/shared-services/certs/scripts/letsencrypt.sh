#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

script_dir=$(realpath "$(dirname "${BASH_SOURCE[0]}")")

storage_account_name=""
fqdn=""
keyvault_name=""
resource_group_name=""
application_gateway_name=""
cert_name=""
password_name=""

function main() {

  parse_args "$@"

  echo "Checking for index.html file in storage account"
  ensure_app_gateway_is_healthy

  local ledir
  ledir="${script_dir}/../letsencrypt"

  mkdir -p "${ledir}/logs"

  echo "Initiating ACME challenge"
  export STORAGE_ACCOUNT_NAME="${storage_account_name}"
  /opt/certbot/bin/certbot certonly \
      --config-dir "${ledir}" \
      --work-dir "${ledir}" \
      --logs-dir "${ledir}"/logs \
      --manual \
      --preferred-challenges=http \
      --manual-auth-hook "${script_dir}"/auth-hook.sh \
      --manual-cleanup-hook "${script_dir}"/cleanup-hook.sh \
      --domain "${fqdn}" \
      --non-interactive \
      --agree-tos \
      --register-unsafely-without-email


  echo "Got cert. Converting to PFX"
  CERT_DIR="${ledir}/live/${fqdn}"
  CERT_PASSWORD=$(openssl rand -base64 30)
  openssl pkcs12 -export \
      -inkey "${CERT_DIR}/privkey.pem" \
      -in "${CERT_DIR}/fullchain.pem" \
      -out "${CERT_DIR}/aci.pfx" \
      -passout "pass:${CERT_PASSWORD}"

  echo "Importing cert to KeyVault ${keyvault_name}"
  sid=$(az keyvault certificate import \
      -o json \
      --vault-name "${keyvault_name}" \
      --name "${cert_name}" \
      --file "${CERT_DIR}/aci.pfx" \
      --password "${CERT_PASSWORD}" \
      | jq -r '.sid')

  echo "Saving certificate password to KV with key ${password_name}"
  az keyvault secret set --name "$password_name" \
    --vault-name "${keyvault_name}" \
    --value "${CERT_PASSWORD}"

  echo "Updating SSL cert in app gateway"
  az network application-gateway ssl-cert update \
      --resource-group "${resource_group_name}" \
      --gateway-name "${application_gateway_name}" \
      --name 'cert-primary' \
      --key-vault-secret-id "${sid}"

}

function parse_args() {
  while [ "${1:-}" != "" ]; do
      case $1 in
      --storage_account_name)      shift; storage_account_name=$1 ;;
      --fqdn)                      shift; fqdn=$1 ;;
      --keyvault_name)             shift; keyvault_name=$1 ;;
      --resource_group_name)       shift; resource_group_name=$1 ;;
      --application_gateway_name)  shift; application_gateway_name=$1 ;;
      --cert_name)                 shift; cert_name=$1 ;;
      --password_name)             shift; password_name=$1 ;;
      *)                           echo "Unexpected argument: '$1'"; usage ;;
      esac

      if [[ -z "${2:-}" ]]; then
        break
      fi

      shift
  done
}

function ensure_app_gateway_is_healthy() {

  echo '<!DOCTYPE html><html lang="en" xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="utf-8"/><title></title></head><body></body></html>' > "index.html"

  indexExists=$(az storage blob list -o json \
      --account-name "${storage_account_name}" \
      --auth-mode login \
      --container-name "\$web" \
      --query "[?name=='index.html'].name" \
      | jq 'length')

  if [[ ${indexExists} -lt 1 ]]; then
      echo "No existing file found. Uploading index.html file"

      az storage blob upload \
          --account-name "${storage_account_name}" \
          --auth-mode login \
          --container-name "\$web" \
          --file index.html \
          --name index.html \
          --no-progress \
          --only-show-errors

      echo "Waiting 30s for app gateway health probe"
      sleep 30s
  else
      echo "index.html already present"
  fi

}

main "$@"
