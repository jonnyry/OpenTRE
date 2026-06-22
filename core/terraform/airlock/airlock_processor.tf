resource "azurerm_service_plan" "airlock_plan" {
  name                = "plan-airlock-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = var.airlock_app_service_plan_sku
  worker_count        = 1
}

resource "azurerm_storage_account" "sa_airlock_processor_func_app" {
  name                              = local.airlock_function_sa_name
  resource_group_name               = var.resource_group_name
  location                          = var.location
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  local_user_enabled                = false
  shared_access_key_enabled         = false
  public_network_access_enabled     = true
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

resource "azurerm_linux_function_app" "airlock_function_app" {
  name                                           = local.airlock_function_app_name
  resource_group_name                            = var.resource_group_name
  location                                       = var.location
  https_only                                     = true
  virtual_network_subnet_id                      = var.airlock_processor_subnet_id
  service_plan_id                                = azurerm_service_plan.airlock_plan.id
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  storage_account_name                           = azurerm_storage_account.sa_airlock_processor_func_app.name
  storage_uses_managed_identity                  = true
  vnet_image_pull_enabled                        = true

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.airlock_id.id]
  }

  app_settings = {
    "SERVICEBUS_CONNECTION_NAME"                              = local.servicebus_connection
    "${local.servicebus_connection}__tenantId"                = azurerm_user_assigned_identity.airlock_id.tenant_id
    "${local.servicebus_connection}__clientId"                = azurerm_user_assigned_identity.airlock_id.client_id
    "${local.servicebus_connection}__credential"              = "managedidentity"
    "${local.servicebus_connection}__fullyQualifiedNamespace" = var.servicebus_fqdn

    "BLOB_CREATED_TOPIC_NAME"                    = azurerm_servicebus_topic.blob_created.name
    "TOPIC_SUBSCRIPTION_NAME"                    = azurerm_servicebus_subscription.airlock_processor.name
    "EVENT_GRID_STEP_RESULT_TOPIC_URI_SETTING"   = azurerm_eventgrid_topic.step_result.endpoint
    "EVENT_GRID_STEP_RESULT_TOPIC_KEY_SETTING"   = azurerm_eventgrid_topic.step_result.primary_access_key
    "EVENT_GRID_DATA_DELETION_TOPIC_URI_SETTING" = azurerm_eventgrid_topic.data_deletion.endpoint
    "EVENT_GRID_DATA_DELETION_TOPIC_KEY_SETTING" = azurerm_eventgrid_topic.data_deletion.primary_access_key
    "WEBSITES_ENABLE_APP_SERVICE_STORAGE"        = false
    "AIRLOCK_STATUS_CHANGED_QUEUE_NAME"          = local.status_changed_queue_name
    "AIRLOCK_SCAN_RESULT_QUEUE_NAME"             = local.scan_result_queue_name
    "AIRLOCK_DATA_DELETION_QUEUE_NAME"           = local.data_deletion_queue_name
    "ENABLE_MALWARE_SCANNING"                    = var.enable_malware_scanning
    "MANAGED_IDENTITY_CLIENT_ID"                 = azurerm_user_assigned_identity.airlock_id.client_id
    "TRE_ID"                                     = var.opentreid
    "WEBSITE_CONTENTOVERVNET"                    = 1
    "STORAGE_ENDPOINT_SUFFIX"                    = "core.windows.net"

    "AzureWebJobsStorage__clientId"   = azurerm_user_assigned_identity.airlock_id.client_id
    "AzureWebJobsStorage__credential" = "managedidentity"

    "EVENT_GRID_STEP_RESULT_CONNECTION"                           = local.step_result_eventgrid_connection
    "${local.step_result_eventgrid_connection}__topicEndpointUri" = azurerm_eventgrid_topic.step_result.endpoint
    "${local.step_result_eventgrid_connection}__credential"       = "managedidentity"
    "${local.step_result_eventgrid_connection}__clientId"         = azurerm_user_assigned_identity.airlock_id.client_id

    "EVENT_GRID_DATA_DELETION_CONNECTION"                           = local.data_deletion_eventgrid_connection
    "${local.data_deletion_eventgrid_connection}__topicEndpointUri" = azurerm_eventgrid_topic.data_deletion.endpoint
    "${local.data_deletion_eventgrid_connection}__credential"       = "managedidentity"
    "${local.data_deletion_eventgrid_connection}__clientId"         = azurerm_user_assigned_identity.airlock_id.client_id
  }

  site_config {
    http2_enabled                                 = true
    always_on                                     = true
    container_registry_managed_identity_client_id = azurerm_user_assigned_identity.airlock_id.client_id
    container_registry_use_managed_identity       = true
    vnet_route_all_enabled                        = true
    ftps_state                                    = "Disabled"
    minimum_tls_version                           = "1.3"
    application_insights_connection_string        = var.applicationinsights_connection_string

    application_stack {
      docker {
        registry_url = data.azurerm_container_registry.mgmt_acr.login_server
        image_name   = var.airlock_processor_image_repository
        image_tag    = local.version
      }
    }

  }

  depends_on = [azurerm_private_endpoint.function_storage]
}

resource "azurerm_monitor_diagnostic_setting" "airlock_function_app" {
  name                       = "diagnostics-airlock-function-${var.opentreid}"
  target_resource_id         = azurerm_linux_function_app.airlock_function_app.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "FunctionAppLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}

resource "azurerm_private_endpoint" "function_storage" {
  for_each = {
    Blob  = var.blob_core_dns_zone_id
    File  = var.file_core_dns_zone_id
    Queue = var.queue_core_dns_zone_id
    Table = var.table_core_dns_zone_id
  }
  name                = "pe-${local.airlock_function_sa_name}-${lower(each.key)}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  lifecycle { ignore_changes = [tags] }

  private_dns_zone_group {
    name                 = "private-dns-zone-group-${local.airlock_function_sa_name}"
    private_dns_zone_ids = [each.value]
  }

  private_service_connection {
    name                           = "psc-${local.airlock_function_sa_name}"
    private_connection_resource_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    is_manual_connection           = false
    subresource_names              = [each.key]
  }
}
