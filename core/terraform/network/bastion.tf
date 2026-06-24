resource "azurerm_public_ip" "bastion_pip" {
  name                = "pip-bas-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"

  lifecycle {
    enabled        = (var.deploy_bastion && (!local.is_bastion_developer_sku))
    ignore_changes = [zones]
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
      subnet_id            = "${azurerm_virtual_network.core.id}/subnets/AzureBastionSubnet"
      public_ip_address_id = azurerm_public_ip.bastion_pip.id
    }
  }

  lifecycle {
    enabled = var.deploy_bastion
  }
}
