resource "azurerm_virtual_network" "ws" {
  name                = "vnet-${var.workspace_resource_name_suffix}"
  location            = var.location
  resource_group_name = var.ws_resource_group_name
  address_space       = local.address_spaces
}

resource "azurerm_subnet" "services" {
  name                 = "ServicesSubnet"
  virtual_network_name = azurerm_virtual_network.ws.name
  resource_group_name  = var.ws_resource_group_name
  address_prefixes     = [local.services_subnet_address_prefix]

  # notice that private endpoints do not adhere to NSG rules
  private_endpoint_network_policies             = "Disabled"
  private_link_service_network_policies_enabled = true
  default_outbound_access_enabled               = false
}

resource "azurerm_subnet" "webapps" {
  name                 = "WebAppsSubnet"
  virtual_network_name = azurerm_virtual_network.ws.name
  resource_group_name  = var.ws_resource_group_name
  address_prefixes     = [local.webapps_subnet_address_prefix]

  # notice that private endpoints do not adhere to NSG rules
  private_endpoint_network_policies             = "Disabled"
  private_link_service_network_policies_enabled = true
  default_outbound_access_enabled               = false

  delegation {
    name = "delegation"

    service_delegation {
      name    = "Microsoft.Web/serverFarms"
      actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
    }
  }

  depends_on = [
    # meant to resolve AnotherOperation errors with one operation in the vnet at a time
    azurerm_subnet.services
  ]
}

resource "azurerm_virtual_network_peering" "ws_core_peer" {
  name                      = "ws-core-peer-${var.workspace_resource_name_suffix}"
  resource_group_name       = var.ws_resource_group_name
  virtual_network_name      = azurerm_virtual_network.ws.name
  remote_virtual_network_id = data.azurerm_virtual_network.core.id

  triggers = {
    remote_address_space = join(",", data.azurerm_virtual_network.core.address_space)
  }

  # meant to resolve AnotherOperation errors with one operation in the vnet at a time
  depends_on = [
    azurerm_subnet.webapps
  ]
}

resource "azurerm_virtual_network_peering" "core_ws_peer" {
  name                      = "core-ws-peer-${var.workspace_resource_name_suffix}"
  resource_group_name       = var.core_resource_group_name
  virtual_network_name      = var.core_vnet_name
  remote_virtual_network_id = azurerm_virtual_network.ws.id

  triggers = {
    remote_address_space = join(",", azurerm_virtual_network.ws.address_space)
  }

  # meant to resolve AnotherOperation errors with one operation in the vnet at a time
  depends_on = [
    azurerm_virtual_network_peering.ws_core_peer
  ]

}

resource "azurerm_subnet_route_table_association" "rt_services_subnet_association" {
  route_table_id = data.azurerm_route_table.rt.id
  subnet_id      = azurerm_subnet.services.id
  depends_on = [
    # meant to resolve AnotherOperation errors with one operation in the vnet at a time
    azurerm_virtual_network_peering.core_ws_peer
  ]
}

resource "azurerm_subnet_route_table_association" "rt_webapps_subnet_association" {
  route_table_id = data.azurerm_route_table.rt.id
  subnet_id      = azurerm_subnet.webapps.id
  depends_on = [
    # meant to resolve AnotherOperation errors with one operation in the vnet at a time
    azurerm_subnet_route_table_association.rt_services_subnet_association
  ]
}

resource "azapi_resource" "dns_policy_vnet_link" {
  type      = "Microsoft.Network/dnsResolverPolicies/virtualNetworkLinks@2023-07-01-preview"
  parent_id = "${var.core_resource_group_id}/providers/Microsoft.Network/dnsResolverPolicies/${var.core_dns_policy_name}"
  name      = azurerm_virtual_network.ws.name
  location  = var.location
  body = {
    properties = {
      virtualNetwork = {
        id = azurerm_virtual_network.ws.id
      }
    }
  }

  lifecycle {
    enabled = var.enable_dns_policy
  }
}
