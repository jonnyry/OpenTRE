locals {
  sb_name                            = "sb-${var.opentreid}"
  sb_workspace_queue_name            = "workspacequeue"
  sb_deployment_status_queue_name    = "deploymentstatus"
  sb_private_endpoint_name           = "pe-${local.sb_name}"
  sb_private_service_connection_name = "psc-${local.sb_name}"
  sb_diagnostic_settings_name        = "diagnostics-${local.sb_name}"
  sb_fqdn                            = "${azurerm_servicebus_namespace.sb.name}.servicebus.windows.net"
}
