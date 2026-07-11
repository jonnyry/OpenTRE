resource "azurerm_user_assigned_identity" "api_identity" {
  name                = "id-api-${var.opentreid}"
  resource_group_name = var.resource_group_name
  isolation_scope     = "Regional"
  location            = var.location
}

resource "azurerm_role_assignment" "resource_group_reader" {
  scope                = var.resource_group_id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "billing_reader" {
  scope                = data.azurerm_subscription.subscription.id
  role_definition_name = "Billing Reader"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "acrpull_role" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "servicebus_sender" {
  scope                = var.servicebus_namespace_id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "servicebus_receiver" {
  scope                = var.servicebus_namespace_id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "keyvault_api_identity_role" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "cosmos_contributor" {
  scope                = var.cosmosdb_account_id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "eventgrid_data_sender_status_changed" {
  scope                = var.airlock_eventgrid_topic_status_changed_id
  role_definition_name = "EventGrid Data Sender"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "eventgrid_data_sender_notification" {
  scope                = var.airlock_eventgrid_topic_airlock_notification_id
  role_definition_name = "EventGrid Data Sender"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "api_sa_data_contributor_export" {
  scope                = var.airlock_storage_account_export_approved_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "api_sa_data_contributor_external" {
  scope                = var.airlock_storage_account_import_external_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "api_sa_data_contributor_import" {
  scope                = var.airlock_storage_account_import_in_progress_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_cosmosdb_sql_role_assignment" "tre_db_contributor" {
  scope               = var.cosmosdb_account_id
  resource_group_name = var.resource_group_name
  account_name        = data.azurerm_cosmosdb_account.tre_db_account.name
  role_definition_id  = data.azurerm_cosmosdb_sql_role_definition.cosmosdb_db_contributor.id
  principal_id        = azurerm_user_assigned_identity.api_identity.principal_id

  depends_on = [azurerm_role_assignment.cosmos_contributor]
}
