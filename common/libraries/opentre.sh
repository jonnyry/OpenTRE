#!/bin/bash

function manifest::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(manifest::get_script_dir)/db.sh"

# ---------------------------------------------------------------------------
# opentre.sh
#
# 1. Why are these variables not in terraform?
#
#  They are required in Bash scripts outside of terraform,
#  some before tofu apply has run, and some after tofu apply
#  has run. The ones after tofu apply has run could be taken
#  from tofu output, however this has its own overhead, so
#  they are kept together here for simplicity.
#
# 2. Why are these variables not in config?
#
# They are derived from other variables, and so are not
# required to be set by the user. They could be in config
# but the number of config variables is already high (GitHub
# secrets are limited to 100 per repo), and it is preferable
# to minimise the number of variables the user has to set.
# ---------------------------------------------------------------------------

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

  local OPENTRE_DB_SCHEMA_VERSION
  OPENTRE_DB_SCHEMA_VERSION=$(db::get_latest_opentre_schema_version)

  local POSTGRES_SERVER_NAME="psql-${OPENTREID}"

  # shellcheck disable=SC2034
  RESULT=(
    [MGMT_RESOURCE_GROUP_NAME]="rg-${OPENTREID}-mgmt"
    [MGMT_STORAGE_ACCOUNT_NAME]="samgmt${OPENTREID}"
    [MGMT_TFSTATE_CONTAINER_NAME]="tfstate"
    [ACR_NAME]="acr${OPENTREID}"
    [CORE_RESOURCE_GROUP_NAME]="rg-${OPENTREID}"
    [CORE_KEYVAULT_NAME]="kv-${OPENTREID}-${AZURE_LOCATION}"
    [CORE_APP_GATEWAY_NAME]="agw-${OPENTREID}"
    [WEB_STORAGE_ACCOUNT_NAME]="saweb${OPENTREID}"
    [WEB_STORAGE_CONTAINER_NAME]="\$web"
    [TRE_FQDN]="${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
    [TRE_URL]="https://${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
    [POSTGRES_SERVER_NAME]="${POSTGRES_SERVER_NAME}"
    [POSTGRES_FQDN]="${POSTGRES_SERVER_NAME}.postgres.database.azure.com"
    [OPENTRE_DB_NAME]="opentre"
    [OPENTRE_DB_SCHEMA_VERSION]="${OPENTRE_DB_SCHEMA_VERSION}"
    [API_PRINCIPAL_NAME]="id-api-${OPENTREID}"
  )
}
