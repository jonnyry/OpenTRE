#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  tofu::inject_inputs_as_tf_vars "all"

  tofu::remove_vm_extensions_from_state

  tofu::tofu_destroy

}

main "$@"
