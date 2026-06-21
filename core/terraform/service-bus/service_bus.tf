resource "azurerm_servicebus_namespace" "sb" {
  name                         = "sb-${var.opentreid}"
  location                     = var.location
  resource_group_name          = var.resource_group_name
  sku                          = "Premium"
  premium_messaging_partitions = "1"
  capacity                     = "1"
  local_auth_enabled           = false

  # See https://docs.microsoft.com/azure/service-bus-messaging/service-bus-service-endpoints
  network_rule_set {
    trusted_services_allowed = true

    # We must enable the Airlock events subnet to access the SB, as the Eventgrid topics can't send messages over PE
    # https://docs.microsoft.com/en-us/azure/event-grid/consume-private-endpoints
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
  name         = "workspacequeue"
  namespace_id = azurerm_servicebus_namespace.sb.id

  partitioning_enabled = false
  requires_session     = true # use sessions here to make sure updates to each resource happen in serial, in order
}

resource "azurerm_servicebus_queue" "service_bus_deployment_status_update_queue" {
  name         = "deploymentstatus"
  namespace_id = azurerm_servicebus_namespace.sb.id

  # The returned payload might be large, especially for errors.
  # Cosmos is the final destination of the messages where 2048 is the limit.
  max_message_size_in_kilobytes = 2048 # default=1024

  partitioning_enabled = false
  requires_session     = true
}

resource "azurerm_private_endpoint" "sbpe" {
  name                = "pe-${azurerm_servicebus_namespace.sb.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.resource_processor_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.servicebus_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-${azurerm_servicebus_namespace.sb.name}"
    private_connection_resource_id = azurerm_servicebus_namespace.sb.id
    is_manual_connection           = false
    subresource_names              = ["namespace"]
  }
}

resource "azurerm_monitor_diagnostic_setting" "sb" {
  name                       = "diagnostics-${azurerm_servicebus_namespace.sb.name}"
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