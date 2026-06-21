resource "azurerm_user_assigned_identity" "api_identity" {
  name                = "id-api-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
}

resource "azurerm_role_assignment" "resource_group_reader" {
  scope                = data.azurerm_resource_group.core_rg.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "billing_reader" {
  scope                = data.azurerm_subscription.subscription.id
  role_definition_name = "Billing Reader"
  principal_id         = azurerm_user_assigned_identity.api_identity.principal_id
}

resource "azurerm_role_assignment" "acrpull_role" {
  scope                = data.azurerm_container_registry.mgmt_acr.id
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

# resource "azurerm_role_assignment" "eventgrid_data_sender_status_changed" {
#   scope                = azurerm_eventgrid_topic.status_changed.id
#   role_definition_name = "EventGrid Data Sender"
#   principal_id         = azurerm_user_assigned_identity.id.principal_id
# }

# resource "azurerm_role_assignment" "eventgrid_data_sender_notification" {
#   scope                = azurerm_eventgrid_topic.airlock_notification.id
#   role_definition_name = "EventGrid Data Sender"
#   principal_id         = azurerm_user_assigned_identity.id.principal_id
# }

# # This might be considered redundent since we give Virtual Machine Contributor
# # at the subscription level, but best to be explicit.
# resource "azurerm_role_assignment" "api_sa_data_contributor" {
#   count                = length(local.api_sa_data_contributor)
#   scope                = local.api_sa_data_contributor[count.index]
#   role_definition_name = "Storage Blob Data Contributor"
#   principal_id         = azurerm_user_assigned_identity.id.principal_id
# }

resource "azurerm_cosmosdb_sql_role_assignment" "tre_db_contributor" {
  scope               = var.cosmosdb_account_id
  resource_group_name = var.resource_group_name
  account_name        = data.azurerm_cosmosdb_account.tre_db_account.name
  role_definition_id  = data.azurerm_cosmosdb_sql_role_definition.cosmosdb_db_contributor.id
  principal_id        = azurerm_user_assigned_identity.api_identity.principal_id

  depends_on = [ azurerm_role_assignment.cosmos_contributor ]
}