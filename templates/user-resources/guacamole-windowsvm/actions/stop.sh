#!/bin/bash

# stop:
#   - terraform:
#       arguments:
#         - "output"
#       description: "Get VM hostname and rg from Terraform outputs"
#       backendConfig:
#         use_azuread_auth: "true"
#         use_oidc: "true"
#         resource_group_name: ${ bundle.parameters.tfstate_resource_group_name }
#         storage_account_name: ${ bundle.parameters.tfstate_storage_account_name }
#         container_name: ${ bundle.parameters.tfstate_container_name }
#         key: ${ bundle.parameters.id }
#       outputs:
#         - name: azure_resource_id
#   - az:
#       description: "Set Azure Cloud Environment"
#       arguments:
#         - cloud
#         - set
#       flags:
#         name: ${ bundle.parameters.azure_environment }
#   - az:
#       description: "Login to Azure"
#       arguments:
#         - login
#       flags:
#         identity:
#         client-id: ${ bundle.credentials.azure_client_id }
#   - az:
#       description: "Stop the VM"
#       arguments:
#         - vm
#         - deallocate
#       flags:
#         ids: ${ bundle.outputs.azure_resource_id }
