resource "azurerm_resource_group" "core" {
  location = var.azure_location
  name     = var.core_resource_group_name
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 0: Foundation ──────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "network" {
  source              = "./network"
  opentreid           = var.opentreid
  location            = var.azure_location
  resource_group_name = azurerm_resource_group.core.name
  core_address_space  = var.core_address_space
  deploy_bastion      = var.deploy_bastion
  bastion_sku         = var.bastion_sku
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 1: Platform primitives ─────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "azure-monitor" {
  source                                   = "./azure-monitor"
  opentreid                                = var.opentreid
  location                                 = var.azure_location
  resource_group_name                      = azurerm_resource_group.core.name
  shared_subnet_id                         = module.network.shared_subnet_id
  azure_monitor_dns_zone_id                = module.network.azure_monitor_dns_zone_id
  azure_monitor_oms_opinsights_dns_zone_id = module.network.azure_monitor_oms_opinsights_dns_zone_id
  azure_monitor_ods_opinsights_dns_zone_id = module.network.azure_monitor_ods_opinsights_dns_zone_id
  azure_monitor_agentsvc_dns_zone_id       = module.network.azure_monitor_agentsvc_dns_zone_id
  blob_core_dns_zone_id                    = module.network.blob_core_dns_zone_id
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 2: Infrastructure services ─────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "dns-policy" {
  source                     = "./dns-policy"
  opentreid                  = var.opentreid
  location                   = var.azure_location
  resource_group_id          = azurerm_resource_group.core.id
  allowed_dns                = []
  core_vnet_id               = module.network.core_vnet_id
  log_analytics_workspace_id = module.azure-monitor.log_analytics_workspace_id
}

module "firewall" {
  source                         = "./firewall"
  opentreid                      = var.opentreid
  location                       = var.azure_location
  resource_group_name            = azurerm_resource_group.core.name
  firewall_sku                   = var.firewall_sku
  firewall_subnet_id             = module.network.azure_firewall_subnet_id
  firewall_management_subnet_id  = module.network.firewall_management_subnet_id
  route_table_name               = module.network.route_table_name
  log_analytics_workspace_id     = module.azure-monitor.log_analytics_workspace_id
  resource_processor_ip_group_id = module.network.resource_processor_ip_group_id
  web_app_ip_group_id            = module.network.web_app_ip_group_id
  airlock_processor_ip_group_id  = module.network.airlock_processor_ip_group_id
  shared_services_ip_group_id    = module.network.shared_services_ip_group_id
}

module "keyvault" {
  source                          = "./keyvault"
  opentreid                       = var.opentreid
  location                        = var.azure_location
  tenant_id                       = var.azure_tenant_id
  resource_group_name             = azurerm_resource_group.core.name
  core_keyvault_name              = var.core_keyvault_name
  log_analytics_workspace_id      = module.azure-monitor.log_analytics_workspace_id
  shared_subnet_id                = module.network.shared_subnet_id
  vault_core_dns_zone_id          = module.network.vault_core_dns_zone_id
  api_client_id                   = var.api_client_id
  api_client_secret               = var.api_client_secret
  application_admin_client_id     = var.application_admin_client_id
  application_admin_client_secret = var.application_admin_client_secret
}

module "servicebus" {
  source                         = "./servicebus"
  opentreid                      = var.opentreid
  location                       = var.azure_location
  resource_group_name            = azurerm_resource_group.core.name
  airlock_events_subnet_id       = module.network.airlock_events_subnet_id
  airlock_notification_subnet_id = module.network.airlock_notification_subnet_id
  resource_processor_subnet_id   = module.network.resource_processor_subnet_id
  servicebus_dns_zone_id         = module.network.servicebus_dns_zone_id
  log_analytics_workspace_id     = module.azure-monitor.log_analytics_workspace_id
}

module "postgres" {
  source                       = "./postgres"
  location                     = var.azure_location
  resource_group_name          = azurerm_resource_group.core.name
  azure_tenant_id              = var.azure_tenant_id
  postgres_server_name         = var.postgres_server_name
  opentre_db_name              = var.opentre_db_name
  opentre_queue_db_name        = var.opentre_queue_db_name
  postgres_sku                 = var.postgres_sku
  shared_subnet_id             = module.network.shared_subnet_id
  postgres_dns_zone_id         = module.network.postgres_dns_zone_id
  administrator_object_id      = var.postgres_admin_group_object_id
  administrator_principal_name = var.postgres_admin_group_name
}

module "storage" {
  source                = "./storage"
  opentreid             = var.opentreid
  location              = var.azure_location
  resource_group_name   = azurerm_resource_group.core.name
  shared_subnet_id      = module.network.shared_subnet_id
  blob_core_dns_zone_id = module.network.blob_core_dns_zone_id
  file_core_dns_zone_id = module.network.file_core_dns_zone_id
}

module "mgmt" {
  source                       = "./mgmt"
  opentreid                    = var.opentreid
  location                     = var.azure_location
  resource_group_name          = var.mgmt_resource_group_name
  mgmt_storage_account_id      = data.azurerm_storage_account.mgmt_storage.id
  mgmt_resource_group_name     = var.mgmt_resource_group_name
  acr_name                     = data.azurerm_container_registry.mgmt_acr.name
  acr_id                       = data.azurerm_container_registry.mgmt_acr.id
  resource_processor_subnet_id = module.network.resource_processor_subnet_id
  shared_subnet_id             = module.network.shared_subnet_id
  blob_core_dns_zone_id        = module.network.blob_core_dns_zone_id
  acr_dns_zone_id              = module.network.azurecr_dns_zone_id
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 3 — Airlock ────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "airlock" {
  source                                = "./airlock"
  opentreid                             = var.opentreid
  location                              = var.azure_location
  subscription_id                       = var.azure_subscription_id
  tenant_id                             = var.azure_tenant_id
  resource_group_name                   = azurerm_resource_group.core.name
  airlock_app_service_plan_sku          = var.airlock_app_service_plan_sku
  acr_id                                = data.azurerm_container_registry.mgmt_acr.id
  acr_url                               = data.azurerm_container_registry.mgmt_acr.login_server
  servicebus_namespace_id               = module.servicebus.servicebus_namespace_id
  servicebus_fqdn                       = module.servicebus.servicebus_fqdn
  airlock_processor_subnet_id           = module.network.airlock_processor_subnet_id
  airlock_events_subnet_id              = module.network.airlock_events_subnet_id
  airlock_storage_subnet_id             = module.network.airlock_storage_subnet_id
  blob_core_dns_zone_id                 = module.network.blob_core_dns_zone_id
  file_core_dns_zone_id                 = module.network.file_core_dns_zone_id
  queue_core_dns_zone_id                = module.network.queue_core_dns_zone_id
  table_core_dns_zone_id                = module.network.table_core_dns_zone_id
  eventgrid_dns_zone_id                 = module.network.eventgrid_dns_zone_id
  enable_malware_scanning               = var.enable_airlock_malware_scanning
  log_analytics_workspace_id            = module.azure-monitor.log_analytics_workspace_id
  applicationinsights_connection_string = module.azure-monitor.app_insights_connection_string
  airlock_processor_image_repository    = local.airlock_processor_image_repository
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 4 — Resource Processor ───────────────────────────
# ─────────────────────────────────────────────────────────────────

module "resource-processor" {
  source                                           = "./resource-processor"
  opentreid                                        = var.opentreid
  location                                         = var.azure_location
  subscription_id                                  = var.azure_subscription_id
  tenant_id                                        = var.azure_tenant_id
  resource_group_name                              = azurerm_resource_group.core.name
  rp_identity_name                                 = var.rp_identity_name
  resource_processor_subnet_id                     = module.network.resource_processor_subnet_id
  acr_id                                           = data.azurerm_container_registry.mgmt_acr.id
  acr_name                                         = data.azurerm_container_registry.mgmt_acr.name
  resource_processor_image_repository              = local.resource_processor_image_repository
  acr_login_server                                 = data.azurerm_container_registry.mgmt_acr.login_server
  postgres_fqdn                                    = module.postgres.fqdn
  opentre_queue_db_name                            = var.opentre_queue_db_name
  opentre_queue_db_schema_version                  = var.opentre_queue_db_schema_version
  service_bus_namespace_id                         = module.servicebus.servicebus_namespace_id
  service_bus_namespace_fqdn                       = module.servicebus.servicebus_fqdn
  service_bus_workspace_queue_name                 = module.servicebus.servicebus_workspace_queue_name
  service_bus_deployment_status_update_queue_name  = module.servicebus.servicebus_deployment_status_update_queue_name
  mgmt_resource_group_name                         = var.mgmt_resource_group_name
  mgmt_storage_account_id                          = data.azurerm_storage_account.mgmt_storage.id
  mgmt_storage_account_name                        = var.mgmt_storage_account_name
  mgmt_tfstate_container_name                      = var.mgmt_tfstate_container_name
  app_insights_connection_string                   = module.azure-monitor.app_insights_connection_string
  key_vault_id                                     = module.keyvault.key_vault_id
  key_vault_name                                   = var.core_keyvault_name
  key_vault_url                                    = module.keyvault.key_vault_uri
  log_analytics_workspace_name                     = module.azure-monitor.log_analytics_workspace_name
  firewall_policy_id                               = module.firewall.firewall_policy_id
  api_client_id                                    = var.api_client_id
  ui_client_id                                     = var.ui_client_id
  resource_processor_vmss_sku                      = var.resource_processor_vmss_sku
  resource_processor_number_processes_per_instance = "1"
  rp_bundle_values                                 = {}
  enable_airlock_malware_scanning                  = var.enable_airlock_malware_scanning
  airlock_malware_scan_result_topic_name           = module.airlock.airlock_malware_scan_result_topic_name
  airlock_import_in_progress_storage_account_name  = module.airlock.airlock_import_in_progress_storage_account_name
  auto_grant_workspace_consent                     = var.auto_grant_workspace_consent
  logging_level                                    = "WARNING"

  depends_on = [
    module.firewall,
    module.mgmt
  ]
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 5 — API ────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "api-webapp" {
  source                                          = "./api-webapp"
  opentreid                                       = var.opentreid
  location                                        = var.azure_location
  subscription_id                                 = var.azure_subscription_id
  tenant_id                                       = var.azure_tenant_id
  resource_group_name                             = azurerm_resource_group.core.name
  resource_group_id                               = azurerm_resource_group.core.id
  api_identity_name                               = var.api_identity_name
  core_app_service_plan_sku                       = var.core_app_service_plan_sku
  opentre_address_space                           = var.tre_address_space
  core_address_space                              = var.core_address_space
  shared_subnet_id                                = module.network.shared_subnet_id
  web_app_subnet_id                               = module.network.web_app_subnet_id
  azurewebsites_dns_zone_id                       = module.network.azurewebsites_dns_zone_id
  acr_id                                          = data.azurerm_container_registry.mgmt_acr.id
  api_image_repository                            = local.api_image_repository
  acr_login_server                                = data.azurerm_container_registry.mgmt_acr.login_server
  key_vault_id                                    = module.keyvault.key_vault_id
  key_vault_uri                                   = module.keyvault.key_vault_uri
  api_client_id_kv_secret_name                    = module.keyvault.api_client_id_kv_secret_name
  api_client_id_kv_secret_version                 = module.keyvault.api_client_id_kv_secret_version
  api_client_secret_kv_secret_name                = module.keyvault.api_client_secret_kv_secret_name
  api_client_secret_kv_secret_version             = module.keyvault.api_client_secret_kv_secret_version
  postgres_fqdn                                   = module.postgres.fqdn
  opentre_db_name                                 = var.opentre_db_name
  opentre_db_schema_version                       = var.opentre_db_schema_version
  opentre_queue_db_name                           = var.opentre_queue_db_name
  opentre_queue_db_schema_version                 = var.opentre_queue_db_schema_version
  airlock_eventgrid_topic_status_changed_id       = module.airlock.airlock_eventgrid_topic_status_changed_id
  airlock_eventgrid_topic_airlock_notification_id = module.airlock.airlock_eventgrid_topic_airlock_notification_id
  airlock_storage_account_import_external_id      = module.airlock.airlock_storage_account_import_external_id
  airlock_storage_account_import_in_progress_id   = module.airlock.airlock_storage_account_import_in_progress_id
  airlock_storage_account_export_approved_id      = module.airlock.airlock_storage_account_export_approved_id
  event_grid_status_changed_topic_endpoint        = module.airlock.event_grid_status_changed_topic_endpoint
  event_grid_airlock_notification_topic_endpoint  = module.airlock.event_grid_airlock_notification_topic_endpoint
  servicebus_namespace_id                         = module.servicebus.servicebus_namespace_id
  service_bus_namespace_fqdn                      = module.servicebus.servicebus_fqdn
  servicebus_workspace_queue_name                 = module.servicebus.servicebus_workspace_queue_name
  servicebus_deployment_status_update_queue_name  = module.servicebus.servicebus_deployment_status_update_queue_name
  servicebus_airlock_step_result_queue_name       = module.airlock.service_bus_step_result_queue_name
  resource_processor_vmss_name                    = module.resource-processor.resource_processor_vmss_name
  app_insights_connection_string                  = module.azure-monitor.app_insights_connection_string
  log_analytics_workspace_id                      = module.azure-monitor.log_analytics_workspace_id
  enable_airlock_email_check                      = false
  logging_level                                   = "WARNING"
  user_management_enabled                         = var.user_management_enabled
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 6 — App Gateway ────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "app-gateway" {
  source                     = "./app-gateway"
  opentreid                  = var.opentreid
  location                   = var.azure_location
  resource_group_name        = azurerm_resource_group.core.name
  app_gateway_name           = var.core_app_gateway_name
  app_gateway_sku            = var.app_gateway_sku
  app_gw_subnet_id           = module.network.app_gw_subnet_id
  shared_subnet_id           = module.network.shared_subnet_id
  static_web_dns_zone_id     = module.network.static_web_dns_zone_id
  api_fqdn                   = module.api-webapp.api_fqdn
  key_vault_id               = module.keyvault.key_vault_id
  web_storage_account_name   = var.web_storage_account_name
  log_analytics_workspace_id = module.azure-monitor.log_analytics_workspace_id
}
