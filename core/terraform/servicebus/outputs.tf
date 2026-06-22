output "servicebus_namespace_id" {
  value = azurerm_servicebus_namespace.sb.id
}

output "servicebus_fqdn" {
  value = azurerm_servicebus_namespace.sb.endpoint
}