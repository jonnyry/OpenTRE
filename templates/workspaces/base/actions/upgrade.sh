#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# shellcheck disable=SC1091
source /template/base/libraries/tofu.sh

function main() {

  tofu::inject_inputs_as_tf_vars "all"
  tofu::tofu_apply

}

main "$@"


  # additionally do the following:
  #
  # - az:
  #     description: "AAD Application Admin Login"
  #     arguments:
  #       - login
  #     flags:
  #       service-principal: ""
  #       username: "${ bundle.credentials.auth_client_id }"
  #       password: "${ bundle.credentials.auth_client_secret }"
  #       tenant: "${ bundle.credentials.auth_tenant_id }"
  #       allow-no-subscriptions: ""
  # - exec:
  #     description: "Update workspace app redirect urls"
  #     command: ./update_redirect_urls.sh
  #     flags:
  #       workspace-api-client-id: "${ bundle.parameters.client_id }"
  #       aad-redirect-uris-b64: "${ bundle.parameters.aad_redirect_uris }"
  #       register-aad-application: "${ bundle.parameters.register_aad_application }"
