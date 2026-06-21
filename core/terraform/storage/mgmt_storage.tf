resource "azurerm_private_endpoint" "mgmtblobpe" {
  name                = "pe-mgmt-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.deploy_resource_group_name
  subnet_id           = var.resource_processor_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-blobcore"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-mgmt-${var.opentreid}"
    private_connection_resource_id = data.azurerm_storage_account.mgmt.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}