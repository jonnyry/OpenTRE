data "azurerm_subnet" "shared" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = var.core_vnet_name
  name                 = "SharedSubnet"
}
data "azurerm_key_vault" "keyvault" {
  name                = var.core_keyvault_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_resource_group" "rg" {
  name = var.core_resource_group_name
}
