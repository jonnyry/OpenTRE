resource "azurerm_private_endpoint" "acrpe" {
  name                = "pe-${var.acr_name}-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-acr"
    private_dns_zone_ids = [var.acr_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-${var.acr_name}-${var.opentreid}"
    private_connection_resource_id = var.acr_id
    is_manual_connection           = false
    subresource_names              = ["registry"]
  }
}
