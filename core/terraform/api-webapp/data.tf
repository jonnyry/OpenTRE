data "local_file" "api_app_version" {
  filename = "${path.root}/../../services/api/_version.py"
}

data "azurerm_subscription" "subscription" {
  subscription_id = var.subscription_id
}

data "azurerm_cosmosdb_account" "tre_db_account" {
  name                = reverse(split("/", var.cosmosdb_account_id))[0]
  resource_group_name = var.resource_group_name
}

data "azurerm_cosmosdb_sql_role_definition" "cosmosdb_db_contributor" {
  resource_group_name = var.resource_group_name
  account_name        = data.azurerm_cosmosdb_account.tre_db_account.name
  role_definition_id  = "00000000-0000-0000-0000-000000000002" # Cosmos DB Built-in Data Contributor
}