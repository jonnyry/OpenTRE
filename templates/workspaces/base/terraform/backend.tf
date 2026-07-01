terraform {
  backend "azurerm" {
    resource_group_name  = var.mgmt_resource_group_name
    storage_account_name = var.mgmt_storage_account_name
    container_name       = var.mgmt_tfstate_container_name
    key                  = "${var.tre_id}-ws-${var.resource_id}.tfstate"
    use_azuread_auth     = true
    use_msi              = true
  }
}
