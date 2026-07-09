#!/bin/bash

# shellcheck disable=SC1091
source /template/base/helpers/tofu.sh

function main() {

  tofu::initialise_tofu
  tofu::tofu_destroy
}

main "$@"
