resource "azurerm_service_plan" "core" {
  name                = "plan-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = var.core_app_service_plan_sku
  worker_count        = 1
}

resource "azurerm_linux_web_app" "api" {
  name                                           = "api-${var.opentreid}"
  resource_group_name                            = var.resource_group_name
  location                                       = var.location
  service_plan_id                                = azurerm_service_plan.core.id
  https_only                                     = true
  key_vault_reference_identity_id                = azurerm_user_assigned_identity.api_identity.id
  virtual_network_subnet_id                      = var.web_app_subnet_id
  public_network_access_enabled                  = false
  ftp_publish_basic_authentication_enabled       = false
  webdeploy_publish_basic_authentication_enabled = false
  vnet_image_pull_enabled                        = true

  app_settings = {
    "APPLICATIONINSIGHTS_CONNECTION_STRING"      = var.app_insights_connection_string
    "APPLICATIONINSIGHTS_STATSBEAT_DISABLED_ALL" = "True"
    "ApplicationInsightsAgent_EXTENSION_VERSION" = "~3"
    "XDT_MicrosoftApplicationInsights_Mode"      = "default"
    "WEBSITES_PORT"                              = "8000"

    # API's lifespan startup blocks (holding the port closed) until the Postgres schema is
    # patched to REQUIRED_SCHEMA_VERSION by the deploy-time migrator, which can take up to
    # ~20 minutes after this container starts. Default App Service container start timeout
    # (230s) is too short for that and would cause repeated restarts; 1800s is the platform max.
    "WEBSITES_CONTAINER_START_TIME_LIMIT"            = "1800"
    "POSTGRES_FQDN"                                  = var.postgres_fqdn
    "POSTGRES_USER"                                  = azurerm_user_assigned_identity.api_identity.name
    "OPENTRE_DB_NAME"                                = var.opentre_db_name
    "OPENTRE_DB_SCHEMA_VERSION"                      = var.opentre_db_schema_version
    "OPENTRE_QUEUE_DB_NAME"                          = var.opentre_queue_db_name
    "OPENTRE_QUEUE_DB_SCHEMA_VERSION"                = var.opentre_queue_db_schema_version
    "SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE"          = var.service_bus_namespace_fqdn
    "EVENT_GRID_STATUS_CHANGED_TOPIC_ENDPOINT"       = var.event_grid_status_changed_topic_endpoint
    "EVENT_GRID_AIRLOCK_NOTIFICATION_TOPIC_ENDPOINT" = var.event_grid_airlock_notification_topic_endpoint
    "SERVICE_BUS_RESOURCE_REQUEST_QUEUE"             = var.servicebus_workspace_queue_name
    "SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE"     = var.servicebus_deployment_status_update_queue_name
    "SERVICE_BUS_STEP_RESULT_QUEUE"                  = var.servicebus_airlock_step_result_queue_name
    "RESOURCE_PROCESSOR_VMSS_NAME"                   = var.resource_processor_vmss_name
    "MANAGED_IDENTITY_CLIENT_ID"                     = azurerm_user_assigned_identity.api_identity.client_id
    "TRE_ID"                                         = var.opentreid
    "RESOURCE_LOCATION"                              = var.location
    "ENABLE_SWAGGER"                                 = false
    "SWAGGER_UI_CLIENT_ID"                           = ""
    "AAD_TENANT_ID"                                  = var.tenant_id
    "API_CLIENT_ID"                                  = local.key_vault_connection_string_api_client_id
    "API_CLIENT_SECRET"                              = local.key_vault_connection_string_api_client_secret
    "RESOURCE_GROUP_NAME"                            = var.resource_group_name
    "SUBSCRIPTION_ID"                                = var.subscription_id
    "CORE_ADDRESS_SPACE"                             = var.core_address_space
    "TRE_ADDRESS_SPACE"                              = var.opentre_address_space
    "AAD_AUTHORITY_URL"                              = local.active_directory_endpoint
    "RESOURCE_MANAGER_ENDPOINT"                      = local.resource_manager_endpoint
    "MICROSOFT_GRAPH_URL"                            = local.microsoft_graph_endpoint
    "STORAGE_ENDPOINT_SUFFIX"                        = local.storage_suffix
    "ENABLE_AIRLOCK_EMAIL_CHECK"                     = var.enable_airlock_email_check
    "LOGGING_LEVEL"                                  = var.logging_level
    "OTEL_RESOURCE_ATTRIBUTES"                       = "service.name=api,service.version=${local.version}"
    "OTEL_EXPERIMENTAL_RESOURCE_DETECTORS"           = "azure_app_service"
    "USER_MANAGEMENT_ENABLED"                        = var.user_management_enabled
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.api_identity.id]
  }

  site_config {
    http2_enabled                                 = true
    vnet_route_all_enabled                        = true
    container_registry_use_managed_identity       = true
    container_registry_managed_identity_client_id = azurerm_user_assigned_identity.api_identity.client_id
    minimum_tls_version                           = "1.3"
    ftps_state                                    = "Disabled"

    application_stack {
      docker_registry_url = "https://${var.acr_login_server}"
      docker_image_name   = "${var.api_image_repository}:${local.version}"
    }
  }

  logs {
    application_logs {
      file_system_level = "Information"
    }

    http_logs {
      file_system {
        retention_in_days = 7
        retention_in_mb   = 100
      }
    }
  }
}

resource "azurerm_private_endpoint" "api_private_endpoint" {
  name                = "pe-api-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.shared_subnet_id

  private_service_connection {
    private_connection_resource_id = azurerm_linux_web_app.api.id
    name                           = "psc-api-${var.opentreid}"
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "privatelink.azurewebsites.net"
    private_dns_zone_ids = [var.azurewebsites_dns_zone_id]
  }
}

resource "azurerm_monitor_diagnostic_setting" "webapp_api" {
  name                       = "diag-${var.opentreid}"
  target_resource_id         = azurerm_linux_web_app.api.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AppServiceHTTPLogs"
  }

  enabled_log {
    category = "AppServiceConsoleLogs"
  }

  enabled_log {
    category = "AppServiceAppLogs"
  }

  enabled_log {
    category = "AppServiceAuditLogs"
  }

  enabled_log {
    category = "AppServiceIPSecAuditLogs"
  }

  enabled_log {
    category = "AppServicePlatformLogs"
  }

  enabled_log {
    category = "AppServiceAntivirusScanAuditLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}
