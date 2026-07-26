resource "azurerm_virtual_network" "core" {
  name                = "vnet-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.core_address_space]
}

resource "azurerm_subnet" "bastion" {
  name                            = "AzureBastionSubnet"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.core.name
  address_prefixes                = [local.bastion_subnet_address_prefix]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet_network_security_group_association" "bastion" {
  subnet_id                 = azurerm_subnet.bastion.id
  network_security_group_id = azurerm_network_security_group.bastion.id
}

resource "azurerm_subnet" "firewall" {
  name                            = "AzureFirewallSubnet"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.core.name
  address_prefixes                = [local.firewall_subnet_address_space]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "app_gw" {
  name                                          = "AppGwSubnet"
  resource_group_name                           = var.resource_group_name
  virtual_network_name                          = azurerm_virtual_network.core.name
  address_prefixes                              = [local.app_gw_subnet_address_prefix]
  private_endpoint_network_policies             = "Disabled"
  private_link_service_network_policies_enabled = true
  default_outbound_access_enabled               = false
}

resource "azurerm_subnet_network_security_group_association" "app_gw" {
  subnet_id                 = azurerm_subnet.app_gw.id
  network_security_group_id = azurerm_network_security_group.app_gw.id
}

resource "azurerm_subnet" "web_app" {
  name                                          = "WebAppSubnet"
  resource_group_name                           = var.resource_group_name
  virtual_network_name                          = azurerm_virtual_network.core.name
  address_prefixes                              = [local.web_app_subnet_address_prefix]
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
}

resource "azurerm_subnet_network_security_group_association" "web_app" {
  subnet_id                 = azurerm_subnet.web_app.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "web_app" {
  subnet_id      = azurerm_subnet.web_app.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "shared" {
  name                              = "SharedSubnet"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.core.name
  address_prefixes                  = [local.shared_services_subnet_address_prefix]
  private_endpoint_network_policies = "Disabled"
  default_outbound_access_enabled   = false
}

resource "azurerm_subnet_network_security_group_association" "shared" {
  subnet_id                 = azurerm_subnet.shared.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "shared" {
  subnet_id      = azurerm_subnet.shared.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "resource_processor" {
  name                              = "ResourceProcessorSubnet"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.core.name
  address_prefixes                  = [local.resource_processor_subnet_address_prefix]
  private_endpoint_network_policies = "Disabled"
  default_outbound_access_enabled   = false
}

resource "azurerm_subnet_network_security_group_association" "resource_processor" {
  subnet_id                 = azurerm_subnet.resource_processor.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "resource_processor" {
  subnet_id      = azurerm_subnet.resource_processor.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "airlock_processor" {
  name                              = "AirlockProcessorSubnet"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.core.name
  address_prefixes                  = [local.airlock_processor_subnet_address_prefix]
  private_endpoint_network_policies = "Disabled"
  default_outbound_access_enabled   = false

  delegation {
    name = "delegation"

    service_delegation {
      name    = "Microsoft.Web/serverFarms"
      actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
    }
  }

  service_endpoints = ["Microsoft.Storage"]
}

resource "azurerm_subnet_network_security_group_association" "airlock_processor" {
  subnet_id                 = azurerm_subnet.airlock_processor.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "airlock_processor" {
  subnet_id      = azurerm_subnet.airlock_processor.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "airlock_storage" {
  name                              = "AirlockStorageSubnet"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.core.name
  address_prefixes                  = [local.airlock_storage_subnet_address_prefix]
  private_endpoint_network_policies = "Disabled"
  default_outbound_access_enabled   = false
}

resource "azurerm_subnet_network_security_group_association" "airlock_storage" {
  subnet_id                 = azurerm_subnet.airlock_storage.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "airlock_storage" {
  subnet_id      = azurerm_subnet.airlock_storage.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "airlock_events" {
  name                              = "AirlockEventsSubnet"
  resource_group_name               = var.resource_group_name
  virtual_network_name              = azurerm_virtual_network.core.name
  address_prefixes                  = [local.airlock_events_subnet_address_prefix]
  private_endpoint_network_policies = "Disabled"
  default_outbound_access_enabled   = false
}

resource "azurerm_subnet_network_security_group_association" "airlock_events" {
  subnet_id                 = azurerm_subnet.airlock_events.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "airlock_events" {
  subnet_id      = azurerm_subnet.airlock_events.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_subnet" "firewall_management" {
  name                            = "AzureFirewallManagementSubnet"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = azurerm_virtual_network.core.name
  address_prefixes                = [local.firewall_management_subnet_address_prefix]
  default_outbound_access_enabled = false
}

resource "azurerm_subnet" "container_app" {
  name                                          = "ContainerAppSubnet"
  resource_group_name                           = var.resource_group_name
  virtual_network_name                          = azurerm_virtual_network.core.name
  address_prefixes                              = [local.container_app_subnet_address_prefix]
  private_endpoint_network_policies             = "Disabled"
  private_link_service_network_policies_enabled = true
  default_outbound_access_enabled               = false

  delegation {
    name = "delegation"

    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "container_app" {
  subnet_id                 = azurerm_subnet.container_app.id
  network_security_group_id = azurerm_network_security_group.default_rules.id
}

resource "azurerm_subnet_route_table_association" "container_app" {
  subnet_id      = azurerm_subnet.container_app.id
  route_table_id = azurerm_route_table.rt.id
}

resource "azurerm_ip_group" "resource_processor" {
  name                = "ipg-resource-processor"
  location            = var.location
  resource_group_name = var.resource_group_name
  cidrs               = [local.resource_processor_subnet_address_prefix]
}

resource "azurerm_ip_group" "shared" {
  name                = "ipg-shared"
  location            = var.location
  resource_group_name = var.resource_group_name
  cidrs               = [local.shared_services_subnet_address_prefix]
}

resource "azurerm_ip_group" "webapp" {
  name                = "ipg-web-app"
  location            = var.location
  resource_group_name = var.resource_group_name
  cidrs               = [local.web_app_subnet_address_prefix]
}

resource "azurerm_ip_group" "airlock_processor" {
  name                = "ipg-airlock-processor"
  location            = var.location
  resource_group_name = var.resource_group_name
  cidrs               = [local.airlock_processor_subnet_address_prefix]
}

resource "azurerm_ip_group" "container_app" {
  name                = "ipg-container-app"
  location            = var.location
  resource_group_name = var.resource_group_name
  cidrs               = [local.container_app_subnet_address_prefix]
}
