resource "azurerm_storage_account" "sa_core" {
  name                              = local.storage_account_name
  resource_group_name               = var.resource_group_name
  location                          = var.location
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = true
  local_user_enabled                = false
  infrastructure_encryption_enabled = true
}

resource "azurerm_private_endpoint" "blobpe" {
  name                = local.storage_account_blob_pe_name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-blobcore"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = local.storage_account_blob_psc_name
    private_connection_resource_id = azurerm_storage_account.sa_core.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_private_endpoint" "filepe" {
  name                = local.storage_account_file_pe_name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-filecore"
    private_dns_zone_ids = [var.file_core_dns_zone_id]
  }

  private_service_connection {
    name                           = local.storage_account_file_psc_name
    private_connection_resource_id = azurerm_storage_account.sa_core.id
    is_manual_connection           = false
    subresource_names              = ["file"]
  }

  depends_on = [azurerm_private_endpoint.blobpe]
}
