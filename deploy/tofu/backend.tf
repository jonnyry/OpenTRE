terraform {
  backend "azurerm" {
    resource_group_name  = local.rg_name
    storage_account_name = local.sa_name
    container_name       = local.container_name
    key                  = local.tfstate_key
    use_azuread_auth     = true
  }
}
