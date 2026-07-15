#!/bin/bash

function opentre::get_tre_fqdn() {
  local OPENTREID="${1:?OPENTREID not set}"
  local AZURE_LOCATION="${2:?AZURE_LOCATION not set}"

  echo "${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
}

function opentre::determine_tre_url() {
  local OPENTREID="${1:?OPENTREID not set}"
  local AZURE_LOCATION="${2:?AZURE_LOCATION not set}"

  local FQDN
  FQDN=$(opentre::get_tre_fqdn "${OPENTREID}" "${AZURE_LOCATION}")

  echo "https://${FQDN}"
}

function opentre::get_derived_vars() {
  local OPENTREID="${1:?OPENTREID not set}"
  local AZURE_LOCATION="${2:?AZURE_LOCATION not set}"
  local -n RESULT="${3:?RESULT nameref not set}"

  # shellcheck disable=SC2034
  RESULT=(
    [MGMT_RESOURCE_GROUP_NAME]="rg-${OPENTREID}-mgmt"
    [MGMT_STORAGE_ACCOUNT_NAME]="sa${OPENTREID}mgmt" # fix
    [MGMT_TFSTATE_CONTAINER_NAME]="tfstate"
    [ACR_NAME]="acr${OPENTREID}"
    [CORE_RESOURCE_GROUP_NAME]="rg-${OPENTREID}"
    [CORE_KEYVAULT_NAME]="kv-${OPENTREID}-${AZURE_LOCATION}"
    [CORE_APP_GATEWAY_NAME]="agw-${OPENTREID}"
    [WEB_STORAGE_ACCOUNT_NAME]="saweb${OPENTREID}"
    [WEB_STORAGE_CONTAINER_NAME]="\$web"
    [TRE_FQDN]="${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
    [TRE_URL]="https://${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
  )
}
