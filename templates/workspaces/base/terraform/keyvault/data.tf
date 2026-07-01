data "azurerm_user_assigned_identity" "resource_processor_vm_id" {
  name                = var.rp_msi_name
  resource_group_name = var.core_resource_group_name
}
