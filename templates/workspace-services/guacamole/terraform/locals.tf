locals {
  short_workspace_id             = substr(var.workspace_id, -4, -1)
  short_service_id               = substr(var.tre_resource_id, -4, -1)
  workspace_resource_name_suffix = "${var.tre_id}-ws-${local.short_workspace_id}"
  service_resource_name_suffix   = "${var.tre_id}-ws-${local.short_workspace_id}-svc-${local.short_service_id}"

  webapp_name   = "guacamole-${local.service_resource_name_suffix}"
  identity_name = "id-${local.webapp_name}"

  ws_resource_group_name   = "rg-${var.tre_id}-ws-${local.short_workspace_id}"
  ws_vnet_name             = "vnet-${var.tre_id}-ws-${local.short_workspace_id}"
  ws_app_insights_name     = "appi-${var.tre_id}-ws-${local.short_workspace_id}"
  ws_app_service_plan_name = "plan-${var.workspace_id}"
  ws_keyvault_name         = lower("kv-${substr(local.workspace_resource_name_suffix, -20, -1)}")

  issuer        = "https://login.microsoftonline.com/${data.azurerm_key_vault_secret.aad_tenant_id.value}/v2.0"
  jwks_endpoint = "https://login.microsoftonline.com/${data.azurerm_key_vault_secret.aad_tenant_id.value}/discovery/v2.0/keys"
  webapp_suffix = "azurewebsites.net"
  api_url       = "https://api-${var.tre_id}.${local.webapp_suffix}"

  template_definition  = yamldecode(file("${path.module}/../template.yaml"))
  guac_img_name_local  = local.template_definition.docker.build.runtime_image.name
  guacamole_image_tag  = replace(replace(replace(data.local_file.version.content, "__version__ = \"", ""), "\"", ""), "\n", "")
  guacamole_image_name = "opentre/runtime/${local.guac_img_name_local}:${local.guacamole_image_tag}"

  guac_drive_name_default    = "transfer"
  guac_drive_path_default    = "/guac-transfer"
  guac_server_layout_default = ""

  guacamole_diagnostic_categories_enabled = [
    "AppServiceHTTPLogs",
    "AppServiceConsoleLogs",
    "AppServiceAppLogs",
    "AppServiceAuditLogs",
    "AppServiceIPSecAuditLogs",
    "AppServicePlatformLogs",
    "AppServiceAntivirusScanAuditLogs"
  ]
}
