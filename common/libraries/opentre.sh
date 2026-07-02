#!/bin/bash

function opentre::determine_tre_url() {
  local OPENTREID="${1:?OPENTREID not set}"
  local AZURE_LOCATION="${2:?AZURE_LOCATION not set}"

  echo "https://${OPENTREID}.${AZURE_LOCATION}.cloudapp.azure.com"
}
