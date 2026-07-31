data "azurerm_user_assigned_identity" "resource_processor_vmss_id" {
  name                = var.vmss_msi_name
  resource_group_name = var.core_resource_group_name
}
