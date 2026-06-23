locals {
  key_vault_name                            = "kv-${var.opentreid}-${var.location}"
  # key_vault_name is suffixed with location in order to prevent errors if an OpenTRE 
  # instance with the same name is deployed to a different region

  key_vault_private_endpoint_name           = "pe-kv-${var.opentreid}"
  key_vault_private_service_connection_name = "psc-kv-${var.opentreid}"
  key_vault_diagnostic_setting_name         = "diagnostics-kv-${var.opentreid}"
}