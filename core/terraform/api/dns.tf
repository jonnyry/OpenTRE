resource "azurerm_private_dns_zone" "api" {
  name                = azurerm_container_app_environment.api.default_domain
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "api" {
  name                  = "api-container-apps-link"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.api.name
  virtual_network_id    = var.core_vnet_id
  registration_enabled  = false
}

resource "azurerm_private_dns_a_record" "api" {
  name                = "*"
  zone_name           = azurerm_private_dns_zone.api.name
  resource_group_name = var.resource_group_name
  ttl                 = 300
  records             = [azurerm_container_app_environment.api.static_ip_address]
}
