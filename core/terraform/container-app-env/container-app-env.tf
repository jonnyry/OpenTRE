resource "azurerm_container_app_environment" "container_app_env" {
  name                               = "cae-${var.opentreid}"
  resource_group_name                = var.resource_group_name
  location                           = var.location
  infrastructure_subnet_id           = var.container_app_subnet_id
  internal_load_balancer_enabled     = true
  logs_destination                   = "azure-monitor"
  infrastructure_resource_group_name = "rg-${var.opentreid}-cae-managed"
  public_network_access              = "Disabled"
  zone_redundancy_enabled            = false

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_private_dns_zone" "private_dns_zone" {
  name                = azurerm_container_app_environment.container_app_env.default_domain
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "vnet_link" {
  name                  = "containerapplink"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.private_dns_zone.name
  virtual_network_id    = var.core_vnet_id
}

resource "azurerm_private_dns_a_record" "container_app_root" {
  name                = "@"
  zone_name           = azurerm_private_dns_zone.private_dns_zone.name
  resource_group_name = var.resource_group_name
  ttl                 = 300
  records             = [azurerm_container_app_environment.container_app_env.static_ip_address]
}

resource "azurerm_private_dns_a_record" "container_app_wildcard" {
  name                = "*"
  zone_name           = azurerm_private_dns_zone.private_dns_zone.name
  resource_group_name = var.resource_group_name
  ttl                 = 300
  records             = [azurerm_container_app_environment.container_app_env.static_ip_address]
}

resource "azurerm_monitor_diagnostic_setting" "container_app_env_diag" {
  name                       = "ds-cae-${azurerm_container_app_environment.container_app_env.name}"
  target_resource_id         = azurerm_container_app_environment.container_app_env.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }

  enabled_log {
    category = "ContainerAppHTTPLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
