# The API needs permissions to stop/start VMs

# TODO: the assigned builtin role gives too wide permissions.
# https://github.com/microsoft/AzureTRE/issues/2389
resource "azurerm_role_assignment" "api_vm_contributor" {
  scope                = var.ws_resource_group_id
  role_definition_name = "Virtual Machine Contributor"
  principal_id         = var.api_principal_id
}

# Needed to include untagged resources in cost reporting #2933
resource "azurerm_role_assignment" "api_reader" {
  scope                = var.ws_resource_group_id
  role_definition_name = "Reader"
  principal_id         = var.api_principal_id
}


