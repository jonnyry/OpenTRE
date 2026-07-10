#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  tofu::inject_inputs_as_tf_vars "all"
  tofu::tofu_destroy

}

main "$@"
