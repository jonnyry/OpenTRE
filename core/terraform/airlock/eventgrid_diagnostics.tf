resource "azurerm_monitor_diagnostic_setting" "airlock_notification_topic" {
  name                       = "${azurerm_eventgrid_topic.airlock_notification.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_topic.airlock_notification.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "PublishFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "step_result_topic" {
  name                       = "${azurerm_eventgrid_topic.step_result.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_topic.step_result.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "PublishFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "status_changed_topic" {
  name                       = "${azurerm_eventgrid_topic.status_changed.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_topic.status_changed.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "PublishFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "data_deletion_topic" {
  name                       = "${azurerm_eventgrid_topic.data_deletion.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_topic.data_deletion.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "PublishFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "scan_result_topic" {
  name                       = "${azurerm_eventgrid_topic.scan_result.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_topic.scan_result.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "PublishFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle {
    enabled = var.enable_malware_scanning
  }
}

resource "azurerm_monitor_diagnostic_setting" "import_inprogress_blob_created" {
  name                       = "${azurerm_eventgrid_system_topic.import_inprogress_blob_created.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_system_topic.import_inprogress_blob_created.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "import_rejected_blob_created" {
  name                       = "${azurerm_eventgrid_system_topic.import_rejected_blob_created.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_system_topic.import_rejected_blob_created.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "import_blocked_blob_created" {
  name                       = "${azurerm_eventgrid_system_topic.import_blocked_blob_created.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_system_topic.import_blocked_blob_created.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "export_approved_blob_created" {
  name                       = "${azurerm_eventgrid_system_topic.export_approved_blob_created.name}-diagnostics"
  target_resource_id         = azurerm_eventgrid_system_topic.export_approved_blob_created.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DeliveryFailures"
  }
  enabled_log {
    category = "DataPlaneRequests"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
