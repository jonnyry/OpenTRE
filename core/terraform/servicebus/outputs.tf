output "servicebus_namespace_id" {
  value = azurerm_servicebus_namespace.sb.id
}
output "servicebus_fqdn" {
  value = local.sb_fqdn
}
output "servicebus_workspace_queue_name" {
  value = azurerm_servicebus_queue.workspacequeue.name
}
output "servicebus_deployment_status_update_queue_name" {
  value = azurerm_servicebus_queue.service_bus_deployment_status_update_queue.name
}
