resource "azurerm_route_table" "rt" {
  name                = "rt-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.azure_location
  tags                = local.tre_core_tags

  lifecycle { ignore_changes = [tags] }
}
