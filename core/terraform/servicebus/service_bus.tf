resource "azurerm_servicebus_namespace" "sb" {
  name                         = local.sb_name
  location                     = var.location
  resource_group_name          = var.resource_group_name
  sku                          = "Premium"
  premium_messaging_partitions = "1"
  capacity                     = "1"
  local_auth_enabled           = false

  network_rule_set {
    trusted_services_allowed      = true
    default_action                = "Deny"
    public_network_access_enabled = true

    network_rules {
      subnet_id                            = var.airlock_events_subnet_id
      ignore_missing_vnet_service_endpoint = false
    }

    network_rules {
      subnet_id                            = var.airlock_notification_subnet_id
      ignore_missing_vnet_service_endpoint = false
    }
  }
}

resource "azurerm_servicebus_queue" "workspacequeue" {
  name         = local.sb_workspace_queue_name
  namespace_id = azurerm_servicebus_namespace.sb.id

  partitioning_enabled = false
  requires_session     = true
}

resource "azurerm_servicebus_queue" "service_bus_deployment_status_update_queue" {
  name                          = local.sb_deployment_status_queue_name
  namespace_id                  = azurerm_servicebus_namespace.sb.id
  max_message_size_in_kilobytes = 2048
  partitioning_enabled          = false
  requires_session              = true
}

resource "azurerm_private_endpoint" "sbpe" {
  name                = local.sb_private_endpoint_name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.resource_processor_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.servicebus_dns_zone_id]
  }

  private_service_connection {
    name                           = local.sb_private_service_connection_name
    private_connection_resource_id = azurerm_servicebus_namespace.sb.id
    is_manual_connection           = false
    subresource_names              = ["namespace"]
  }
}

resource "azurerm_monitor_diagnostic_setting" "sb" {
  name                       = local.sb_diagnostic_settings_name
  target_resource_id         = azurerm_servicebus_namespace.sb.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "OperationalLogs"
  }

  enabled_log {
    category = "VNetAndIPFilteringLogs"
  }

  enabled_log {
    category = "RuntimeAuditLogs"
  }

  enabled_log {
    category = "ApplicationMetricsLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}