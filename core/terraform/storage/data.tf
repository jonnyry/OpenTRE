data "azurerm_storage_account" "mgmt" {
  resource_group_name = var.deploy_resource_group_name
  name                = var.deploy_storage_account_name
}