data "azurerm_user_assigned_identity" "api_id" {
  name                = "id-api-${var.tre_id}"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_user_assigned_identity" "resource_processor_vm_id" {
  name                = "id-vmss-${var.tre_id}"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_resource_group" "core" {
  name = var.core_resource_group_name
}
