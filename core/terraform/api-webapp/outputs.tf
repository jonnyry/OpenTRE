output "api_fqdn" {
  value = azurerm_linux_web_app.api.default_hostname
}

output "api_identity_principal_id" {
  value = azurerm_user_assigned_identity.api_identity.principal_id
}
