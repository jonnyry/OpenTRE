locals {
  version = replace(replace(replace(data.local_file.api_app_version.content, "__version__ = \"", ""), "\"", ""), "\n", "")

  active_directory_endpoint = "https://login.microsoftonline.com"
  microsoft_graph_endpoint  = "https://graph.microsoft.com"
  resource_manager_endpoint = "https://management.azure.com"
  storage_suffix            = "core.windows.net"

  key_vault_connection_string_api_client_id     = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/${var.api_client_id_kv_secret_name}/${var.api_client_id_kv_secret_version})"
  key_vault_connection_string_api_client_secret = "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/${var.api_client_secret_kv_secret_name}}/${var.api_client_secret_kv_secret_version})"
}
