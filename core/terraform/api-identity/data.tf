data "azurerm_resource_group" "core_rg" {
    name = var.resource_group_name
}

data "azurerm_container_registry" "mgmt_acr" {
  name                = var.acr_name
  resource_group_name = var.deploy_resource_group_name
}
