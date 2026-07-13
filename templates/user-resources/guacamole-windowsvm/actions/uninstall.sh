#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  tofu::inject_inputs_as_tf_vars "all"

  # (https://github.com/hashicorp/terraform-provider-azurerm/issues/6098)
  echo "> Removing VM extensions from state"
  tofu::remove_vm_extensions_from_state

  tofu::tofu_destroy

}

main "$@"
