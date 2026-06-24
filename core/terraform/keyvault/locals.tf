locals {
  key_vault_private_endpoint_name           = "pe-kv-${var.opentreid}"
  key_vault_private_service_connection_name = "psc-kv-${var.opentreid}"
  key_vault_diagnostic_setting_name         = "diagnostics-kv-${var.opentreid}"
}