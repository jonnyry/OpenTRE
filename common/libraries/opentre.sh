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

function opentre::get_web_storage_container_name() {
  echo "\$web"
}
