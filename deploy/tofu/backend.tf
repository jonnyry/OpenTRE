terraform {
  backend "azurerm" {
    resource_group_name  = var.deploy_resource_group_name
    storage_account_name = var.deploy_storage_account_name
    container_name       = var.deploy_tfstate_container_name
    key                  = "bootstrap.tfstate"
    use_azuread_auth     = true
  }
}
