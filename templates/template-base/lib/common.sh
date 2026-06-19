#!/usr/bin/env bash

# Call at the start of every action script
tre_init() {
    az_login
    tf_init
}

az_login() {
    if [[ "${ARM_USE_MSI:-false}" == "true" ]]; then
        az login --identity --username "${ARM_CLIENT_ID}"
    else
        az login --service-principal \
            --username "${ARM_CLIENT_ID}" \
            --password "${ARM_CLIENT_SECRET}" \
            --tenant "${ARM_TENANT_ID}" >/dev/null
    fi
    az account set --subscription "${ARM_SUBSCRIPTION_ID}"
}

tf_init() {
    # State key mirrors the current porter convention: <tre_id>-<type>-<resource_id>
    local state_key="${TRE_PARAM_TRE_ID}-${TRE_RESOURCE_TYPE:-ws}-${TRE_PARAM_ID}"
    terraform -chdir="${BUNDLE_DIR}/tf" init \
        -backend-config="resource_group_name=${TRE_PARAM_TFSTATE_RESOURCE_GROUP_NAME}" \
        -backend-config="storage_account_name=${TRE_PARAM_TFSTATE_STORAGE_ACCOUNT_NAME}" \
        -backend-config="container_name=${TRE_PARAM_TFSTATE_CONTAINER_NAME}" \
        -backend-config="key=${state_key}" \
        -reconfigure
}

# Reads terraform output -json and writes /tre/outputs/outputs.json
tf_capture_outputs() {
    mkdir -p /tre/outputs
    terraform -chdir="${BUNDLE_DIR}/tf" output -json > /tre/outputs/outputs.json
}