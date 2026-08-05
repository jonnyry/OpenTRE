resource "azurerm_public_ip" "fwtransit" {
  name                = "pip-fw-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"

  lifecycle {
    ignore_changes = [ip_tags, zones]
  }
}

resource "azurerm_public_ip" "fwmanagement" {
  name                = "pip-fw-management-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"

  lifecycle {
    enabled        = local.firewall_is_basic
    ignore_changes = [ip_tags, zones]
  }
}

resource "azurerm_firewall" "fw" {
  name                = local.firewall_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_tier            = var.firewall_sku
  sku_name            = "AZFW_VNet"
  firewall_policy_id  = azurerm_firewall_policy.root.id

  ip_configuration {
    name                 = "fw-ip-configuration"
    subnet_id            = var.firewall_subnet_id
    public_ip_address_id = azurerm_public_ip.fwtransit.id
  }

  dynamic "management_ip_configuration" {
    for_each = (local.firewall_is_basic) ? [1] : []
    content {
      name                 = "mgmtconfig"
      subnet_id            = var.firewall_management_subnet_id
      public_ip_address_id = azurerm_public_ip.fwmanagement.id
    }
  }
}

resource "azurerm_firewall_policy" "root" {
  name                = local.firewall_policy_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.firewall_sku
}

data "azurerm_monitor_diagnostic_categories" "firewall" {
  resource_id = azurerm_firewall.fw.id
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  name                           = "diagnostics-fw-${var.opentreid}"
  target_resource_id             = azurerm_firewall.fw.id
  log_analytics_workspace_id     = var.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  dynamic "enabled_log" {
    for_each = setintersection(data.azurerm_monitor_diagnostic_categories.firewall.log_category_types, local.firewall_diagnostic_categories_enabled)
    content {
      category = enabled_log.value
    }
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
