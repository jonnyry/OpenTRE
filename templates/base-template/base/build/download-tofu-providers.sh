#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# download-tofu-providers.sh
#
# Downloads the terraform providers for the base template. This is needed
# because the base template is used in a docker build and there is no network
# connectivity when the template is run. This script is called as part of the
# docker build to download the providers and cache them in the image.
# ---------------------------------------------------------------------------

function main() {
  local TERRAFORM_DIR="/template/terraform"
  local MAX_RETRIES=3
  local RETRY

  export TF_REGISTRY_CLIENT_TIMEOUT="30"  # mitigate tofu init errors
  export GODEBUG="http2client=0"          # mitigate tofu init errors

  for RETRY in $(seq 1 $MAX_RETRIES); do

    if tofu -chdir="$TERRAFORM_DIR" init -upgrade -backend=false 2>&1; then
      exit 0
    fi

    echo "Tofu init error, retrying ($RETRY/$MAX_RETRIES)..."
    sleep 5
  done

  echo "Max retries reached, quitting"
  exit 1

}

main "$@"
