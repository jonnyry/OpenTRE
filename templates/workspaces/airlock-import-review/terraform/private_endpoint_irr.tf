data "azurerm_storage_account" "sa_import_inprogress" {
  name                = var.airlock_import_in_progress_storage_account_name
  resource_group_name = local.irr_core_resource_group_name
}

resource "azurerm_private_endpoint" "sa_import_inprogress_pe" {
  name                = "stg-ip-import-blob-${local.irr_ws_resource_name_suffix}"
  location            = local.irr_ws_location
  resource_group_name = local.irr_ws_resource_group_name
  subnet_id           = local.irr_services_subnet_id

  private_service_connection {
    name                           = "psc-stg-ip-import-blob-${local.irr_ws_resource_name_suffix}"
    private_connection_resource_id = data.azurerm_storage_account.sa_import_inprogress.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_private_dns_zone" "sa_import_inprogress_blob" {
  name                = "${data.azurerm_storage_account.sa_import_inprogress.name}.privatelink.blob.core.windows.net}"
  resource_group_name = local.irr_ws_resource_group_name

  depends_on = [azurerm_private_endpoint.sa_import_inprogress_pe]
}

resource "azurerm_private_dns_a_record" "sa_import_inprogress_blob" {
  name                = "@"
  zone_name           = azurerm_private_dns_zone.sa_import_inprogress_blob.name
  resource_group_name = local.irr_ws_resource_group_name
  ttl                 = 300
  records             = [azurerm_private_endpoint.sa_import_inprogress_pe.private_service_connection[0].private_ip_address]

}

resource "azurerm_private_dns_zone_virtual_network_link" "sa_import_inprogress_blob" {
  name                  = "vnl-stg-ip-import-blob-${local.irr_ws_resource_name_suffix}"
  resource_group_name   = local.irr_ws_resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.sa_import_inprogress_blob.name
  virtual_network_id    = module.network.vnet_id

  depends_on = [azurerm_private_dns_a_record.sa_import_inprogress_blob]
}
