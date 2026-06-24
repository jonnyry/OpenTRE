# the zones defined in this file aren't used by the core system,
# but are a preperation for shared/workspace services deployment.

# please note there is additionally a nexus private dns zone that lives
# in the app gateway module due to having a dependency on the app_gateway_fqdn


# shared services require a DNS zone and a core vnet link
#
resource "azurerm_private_dns_zone" "non_core_shared_services" {
  for_each            = local.private_dns_zones_shared_services
  name                = each.key
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "vnet_link_non_core_shared_services" {
  for_each              = local.private_dns_zones_shared_services
  resource_group_name   = var.resource_group_name
  virtual_network_id    = azurerm_virtual_network.core.id
  private_dns_zone_name = azurerm_private_dns_zone.non_core_shared_services[each.key].name
  name                  = azurerm_private_dns_zone.non_core_shared_services[each.key].name
  registration_enabled  = false
}


# workspace services require a DNS zone only and manage the vnet link themselves
#
resource "azurerm_private_dns_zone" "non_core_workspace_services" {
  for_each            = local.private_dns_zones_workspace_services
  name                = each.key
  resource_group_name = var.resource_group_name
}
