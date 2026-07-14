#!/bin/bash

function az::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(az::get_script_dir)/inputs.sh"

function az::login() {

  local VMSS_MSI_ID
  VMSS_MSI_ID=$(inputs::get_base_var "vmss_msi_id")

  az::run login \
    --identity \
    --client-id "$VMSS_MSI_ID" \
    --output table
}

function az::run() {
  az "$@"
}
