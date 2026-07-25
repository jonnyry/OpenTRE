resource "azurerm_container_app_environment" "api" {
  name                               = "cae-${var.opentreid}"
  resource_group_name                = var.resource_group_name
  location                           = var.location
  infrastructure_subnet_id           = var.web_app_subnet_id
  internal_load_balancer_enabled     = true
  log_analytics_workspace_id         = var.log_analytics_workspace_id
  infrastructure_resource_group_name = "rg-${var.opentreid}-cae-managed"

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_container_app" "api" {
  name                         = "api-${var.opentreid}"
  resource_group_name          = var.resource_group_name
  container_app_environment_id = azurerm_container_app_environment.api.id
  revision_mode                = "Single"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.api_identity.id]
  }

  registry {
    server   = var.acr_login_server
    identity = azurerm_user_assigned_identity.api_identity.id
  }

  secret {
    name                = "api-client-id"
    key_vault_secret_id = local.api_client_id_kv_secret_id
    identity            = azurerm_user_assigned_identity.api_identity.id
  }

  secret {
    name                = "api-client-secret"
    key_vault_secret_id = local.api_client_secret_kv_secret_id
    identity            = azurerm_user_assigned_identity.api_identity.id
  }

  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 8000

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 1
    max_replicas = 1

    container {
      name   = "api"
      image  = "${var.acr_login_server}/${var.api_image_repository}:${local.version}"
      cpu    = local.api_container_app_allocation.cpu
      memory = local.api_container_app_allocation.memory

      dynamic "env" {
        for_each = {
          APPLICATIONINSIGHTS_CONNECTION_STRING          = var.app_insights_connection_string
          APPLICATIONINSIGHTS_STATSBEAT_DISABLED_ALL     = "True"
          POSTGRES_FQDN                                  = var.postgres_fqdn
          POSTGRES_USER                                  = azurerm_user_assigned_identity.api_identity.name
          OPENTRE_DB_NAME                                = var.opentre_db_name
          OPENTRE_DB_SCHEMA_VERSION                      = var.opentre_db_schema_version
          OPENTRE_QUEUE_DB_NAME                          = var.opentre_queue_db_name
          OPENTRE_QUEUE_DB_SCHEMA_VERSION                = var.opentre_queue_db_schema_version
          EVENT_GRID_STATUS_CHANGED_TOPIC_ENDPOINT       = var.event_grid_status_changed_topic_endpoint
          EVENT_GRID_AIRLOCK_NOTIFICATION_TOPIC_ENDPOINT = var.event_grid_airlock_notification_topic_endpoint
          AIRLOCK_STORAGE_ACCOUNT_NAME                   = var.airlock_processor_storage_account_name
          AIRLOCK_STEP_RESULT_QUEUE_NAME                 = var.airlock_step_result_queue_name
          RESOURCE_PROCESSOR_VMSS_NAME                   = var.resource_processor_vmss_name
          MANAGED_IDENTITY_CLIENT_ID                     = azurerm_user_assigned_identity.api_identity.client_id
          TRE_ID                                         = var.opentreid
          RESOURCE_LOCATION                              = var.location
          ENABLE_SWAGGER                                 = "false"
          SWAGGER_UI_CLIENT_ID                           = ""
          AAD_TENANT_ID                                  = var.tenant_id
          RESOURCE_GROUP_NAME                            = var.resource_group_name
          SUBSCRIPTION_ID                                = var.subscription_id
          CORE_ADDRESS_SPACE                             = var.core_address_space
          TRE_ADDRESS_SPACE                              = var.opentre_address_space
          AAD_AUTHORITY_URL                              = local.active_directory_endpoint
          RESOURCE_MANAGER_ENDPOINT                      = local.resource_manager_endpoint
          MICROSOFT_GRAPH_URL                            = local.microsoft_graph_endpoint
          STORAGE_ENDPOINT_SUFFIX                        = local.storage_suffix
          ENABLE_AIRLOCK_EMAIL_CHECK                     = var.enable_airlock_email_check
          LOGGING_LEVEL                                  = var.logging_level
          OTEL_RESOURCE_ATTRIBUTES                       = "service.name=api,service.version=${local.version}"
          USER_MANAGEMENT_ENABLED                        = var.user_management_enabled
        }
        content {
          name  = env.key
          value = env.value
        }
      }

      env {
        name        = "API_CLIENT_ID"
        secret_name = "api-client-id"
      }

      env {
        name        = "API_CLIENT_SECRET"
        secret_name = "api-client-secret"
      }

      # API's lifespan startup blocks (holding the port closed) until the Postgres schema is
      # patched to REQUIRED_SCHEMA_VERSION by the deploy-time migrator, which can take up to
      # ~20 minutes after this container starts. Sized generously to cover that.
      # startup_probe {
      #   transport               = "TCP"
      #   port                    = 8000
      #   initial_delay           = 30
      #   interval_seconds        = 30
      #   failure_count_threshold = 60
      # }
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "container_app_api" {
  name                       = "diag-${var.opentreid}"
  target_resource_id         = azurerm_container_app.api.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}

resource "azurerm_monitor_diagnostic_setting" "container_app_environment_api" {
  name                       = "diag-env-${var.opentreid}"
  target_resource_id         = azurerm_container_app_environment.api.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "ContainerAppConsoleLogs"
  }

  enabled_log {
    category = "ContainerAppSystemLogs"
  }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}
