resource "azurerm_route" "default_route" {
  name                   = "DefaultRoute"
  resource_group_name    = var.resource_group_name
  route_table_name       = var.route_table_name
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = one(azurerm_firewall.fw.ip_configuration).private_ip_address
}
