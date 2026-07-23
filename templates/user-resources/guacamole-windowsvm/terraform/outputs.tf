output "ip" {
  value = azurerm_network_interface.internal.private_ip_address
}
output "hostname" {
  value = azurerm_windows_virtual_machine.windowsvm.name
}
output "connection_uri" {
  value = "https://${data.azurerm_linux_web_app.ws_guacamole.default_hostname}/?/client/${textencodebase64("${azurerm_windows_virtual_machine.windowsvm.name}\u0000c\u0000azuretre", "UTF-8")}"
}
output "azure_resource_id" {
  value = azurerm_windows_virtual_machine.windowsvm.id
}
output "vm_username" {
  value = local.admin_username
}
output "vm_password_secret_name" {
  value = local.kv_secret_name_vm_password
}
output "keyvault_name" {
  value = local.ws_keyvault_name
}
