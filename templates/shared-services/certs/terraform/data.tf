data "azurerm_resource_group" "rg" {
  name = var.core_resource_group_name
}

data "azurerm_key_vault" "key_vault" {
  name                = var.core_keyvault_name
  resource_group_name = data.azurerm_resource_group.rg.name
}

data "azurerm_subnet" "app_gw_subnet" {
  name                 = "AppGwSubnet"
  virtual_network_name = var.core_vnet_name
  resource_group_name  = data.azurerm_resource_group.rg.name
}

data "azurerm_user_assigned_identity" "resource_processor_vmss_id" {
  name                = var.id_vmss_name
  resource_group_name = data.azurerm_resource_group.rg.name
}

data "azurerm_virtual_network" "core" {
  name                = var.core_vnet_name
  resource_group_name = data.azurerm_resource_group.rg.name
}

data "azurerm_subnet" "sharedsubnet" {
  name                 = "SharedSubnet"
  virtual_network_name = data.azurerm_virtual_network.core.name
  resource_group_name  = data.azurerm_virtual_network.core.resource_group_name
}

data "azurerm_private_dns_zone" "blobcore" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = data.azurerm_resource_group.rg.name
}

data "azurerm_private_dns_zone" "webcore" {
  name                = "privatelink.web.core.windows.net"
  resource_group_name = data.azurerm_resource_group.rg.name
}
