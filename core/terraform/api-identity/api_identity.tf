resource "azurerm_user_assigned_identity" "api_identity" {
  name                = "id-api-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
}
