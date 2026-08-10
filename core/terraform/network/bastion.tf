resource "azurerm_public_ip" "bastion_pip" {
  name                = "pip-bas-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"

  lifecycle {
    enabled        = (var.deploy_bastion && (!local.is_bastion_developer_sku))
    ignore_changes = [ip_tags, zones]
  }
}

resource "azurerm_bastion_host" "bastion" {
  name                = "bas-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.bastion_sku
  virtual_network_id  = local.is_bastion_developer_sku ? azurerm_virtual_network.core.id : null

  dynamic "ip_configuration" {
    for_each = (local.is_bastion_developer_sku) ? [] : [1]
    content {
      name                 = "configuration"
      subnet_id            = azurerm_subnet.bastion.id
      public_ip_address_id = azurerm_public_ip.bastion_pip.id
    }
  }

  lifecycle {
    enabled = var.deploy_bastion
  }

  # Azure rejects a Bastion create unless the core VNET is in a Succeeded provisioning state, and
  # every subnet create/update puts the VNET into Updating. The Standard SKU picks up an implicit
  # dependency via azurerm_subnet.bastion, but the Developer SKU only references the VNET itself,
  # so Terraform is free to schedule it alongside the remaining subnet work. Wait for all of it.
  depends_on = [
    azurerm_subnet.airlock_events,
    azurerm_subnet.airlock_processor,
    azurerm_subnet.airlock_storage,
    azurerm_subnet.app_gw,
    azurerm_subnet.bastion,
    azurerm_subnet.firewall,
    azurerm_subnet.firewall_management,
    azurerm_subnet.resource_processor,
    azurerm_subnet.shared,
    azurerm_subnet.web_app,
    azurerm_subnet_network_security_group_association.airlock_events,
    azurerm_subnet_network_security_group_association.airlock_processor,
    azurerm_subnet_network_security_group_association.airlock_storage,
    azurerm_subnet_network_security_group_association.app_gw,
    azurerm_subnet_network_security_group_association.bastion,
    azurerm_subnet_network_security_group_association.resource_processor,
    azurerm_subnet_network_security_group_association.shared,
    azurerm_subnet_network_security_group_association.web_app,
    azurerm_subnet_route_table_association.airlock_events,
    azurerm_subnet_route_table_association.airlock_processor,
    azurerm_subnet_route_table_association.airlock_storage,
    azurerm_subnet_route_table_association.resource_processor,
    azurerm_subnet_route_table_association.shared,
    azurerm_subnet_route_table_association.web_app,
  ]
}
