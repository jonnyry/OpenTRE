#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

# shellcheck disable=SC1091
source /template/base/libraries/template.sh

function main() {

  tofu::inject_inputs_as_tf_vars "all"

  tofu::tofu_destroy

}

main "$@"
