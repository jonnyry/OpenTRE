resource "azurerm_resource_group" "deploy" {
  name     = var.deploy_resource_group_name
  location = var.azure_location

  tags = {
    opentre_id = var.opentreid
    managed_by = "opentofu"
  }
}

resource "azurerm_storage_account" "tfstate" {
  name                              = var.deploy_storage_account_name
  resource_group_name               = azurerm_resource_group.deploy.name
  location                          = azurerm_resource_group.deploy.location
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  cross_tenant_replication_enabled  = false
  allow_nested_items_to_be_public   = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  infrastructure_encryption_enabled = true
  sftp_enabled                      = false

  blob_properties {
    versioning_enabled = true
  }

  tags = {
    opentre_id = var.opentreid
    managed_by = "opentofu"
  }
}

resource "azurerm_storage_container" "tfstate" {
  name                  = var.deploy_tfstate_container_name
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

resource "azurerm_container_registry" "shared_acr" {
  name                = var.acr_name
  resource_group_name = azurerm_resource_group.deploy.name
  location            = azurerm_resource_group.deploy.location
  sku                 = "Premium"
  admin_enabled       = false

  tags = {
    opentre_id = var.opentreid
    managed_by = "opentofu"
  }  
}