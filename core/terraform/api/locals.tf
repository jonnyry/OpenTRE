locals {
  version = replace(replace(replace(data.local_file.api_app_version.content, "__version__ = \"", ""), "\"", ""), "\n", "")

  active_directory_endpoint = "https://login.microsoftonline.com"
  microsoft_graph_endpoint  = "https://graph.microsoft.com"
  resource_manager_endpoint = "https://management.azure.com"
  storage_suffix            = "core.windows.net"

  api_client_id_kv_secret_id     = "${var.key_vault_uri}secrets/${var.api_client_id_kv_secret_name}/${var.api_client_id_kv_secret_version}"
  api_client_secret_kv_secret_id = "${var.key_vault_uri}secrets/${var.api_client_secret_kv_secret_name}/${var.api_client_secret_kv_secret_version}"

  api_container_app_sizes = {
    "0.5,1Gi" = { cpu = 0.5, memory = "1Gi" }
    "1.0,2Gi" = { cpu = 1.0, memory = "2Gi" }
    "2.0,4Gi" = { cpu = 2.0, memory = "4Gi" }
    "3.0,6Gi" = { cpu = 3.0, memory = "6Gi" }
    "4.0,8Gi" = { cpu = 4.0, memory = "8Gi" }
  }
  api_container_app_allocation = local.api_container_app_sizes[var.api_container_app_allocation]
}
