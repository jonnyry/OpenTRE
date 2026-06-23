resource "azurerm_private_endpoint" "mgmtblobpe" {
  name                = local.mgmt_storage_account_blob_pe_name
  location            = var.location
  resource_group_name = var.deploy_resource_group_name
  subnet_id           = var.resource_processor_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-blobcore"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = local.mgmt_storage_account_blob_psc_name
    private_connection_resource_id = var.deploy_storage_account_id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}