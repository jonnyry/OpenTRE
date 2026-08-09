data "azurerm_resource_group" "ws" {
  name = local.workspace_resource_group_name
}

data "azurerm_virtual_network" "ws" {
  name                = local.workspace_vnet_name
  resource_group_name = local.workspace_resource_group_name
}

data "azurerm_key_vault" "ws" {
  name                = local.workspace_keyvault_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_subnet" "ws_services" {
  name                 = "ServicesSubnet"
  virtual_network_name = data.azurerm_virtual_network.ws.name
  resource_group_name  = data.azurerm_resource_group.ws.name
}

data "azurerm_private_dns_zone" "core_mysql" {
  name                = "privatelink.mysql.database.azure.com"
  resource_group_name = var.core_resource_group_name
}
