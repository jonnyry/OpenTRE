resource "azurerm_service_plan" "workspace" {
  name                = "plan-${var.tre_resource_id}"
  location            = var.azure_location
  resource_group_name = var.ws_resource_group_name
  os_type             = "Linux"
  sku_name            = var.app_service_plan_sku
}
