#!/bin/bash

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {


  tofu::tofu_apply

}

main "$@"
