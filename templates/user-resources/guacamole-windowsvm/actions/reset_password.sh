#!/bin/bash

# reset_password:
#   - terraform:
#       arguments:
#         - "output"
#       description: "Get VM details from Terraform outputs"
#       backendConfig:
#         use_azuread_auth: "true"
#         use_oidc: "true"
#         resource_group_name: ${ bundle.parameters.tfstate_resource_group_name }
#         storage_account_name: ${ bundle.parameters.tfstate_storage_account_name }
#         container_name: ${ bundle.parameters.tfstate_container_name }
#         key: ${ bundle.parameters.id }
#       outputs:
#         - name: azure_resource_id
#         - name: vm_username
#         - name: vm_password_secret_name
#         - name: keyvault_name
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
#   - exec:
#       description: "Reset password and persist to keyvault"
#       suppress-output: true
#       command: ./reset_password.sh
#       arguments:
#         - ${ bundle.outputs.vm_password_secret_name }
#         - ${ bundle.outputs.keyvault_name }
#         - ${ bundle.outputs.vm_username }
#         - ${ bundle.outputs.azure_resource_id }
