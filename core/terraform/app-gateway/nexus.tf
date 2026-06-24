# this lives here rather in network, due to its requirement of the app_gateway_fqdn

resource "azurerm_private_dns_zone" "nexus" {
  name                = "nexus-${local.app_gateway_fqdn}"
  resource_group_name = var.resource_group_name
}