resource "azurerm_user_assigned_identity" "api_identity" {
  name = "id-api-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
}

# azure role assignments for services that are not created yet are created alongside their respective services
# (e.g. Cosmos, Service Bus, App Gateway)
#
# azure role assignments below reflect those for services/resources that have already been created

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