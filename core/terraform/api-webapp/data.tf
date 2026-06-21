data "azurerm_subscription" "subscription" {
  subscription_id = var.subscription_id
}

data "azurerm_resource_group" "core_rg" {
  name     = var.resource_group_name
}

data "azurerm_container_registry" "mgmt_acr" {
  name                = var.acr_name
  resource_group_name = var.deploy_resource_group_name
}

data "azurerm_cosmosdb_account" "tre_db_account" {
  name = provider::azurerm::parse_resource_id(var.cosmosdb_account_id)["name"]
  resource_group_name = var.resource_group_name
}

data "azurerm_cosmosdb_sql_role_definition" "cosmosdb_db_contributor" {
  resource_group_name = var.resource_group_name
  account_name        = data.azurerm_cosmosdb_account.tre_db_account.name
  role_definition_id  = "00000000-0000-0000-0000-000000000002" # Cosmos DB Built-in Data Contributor
}