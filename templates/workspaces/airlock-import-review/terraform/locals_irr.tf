locals {
  irr_core_resource_group_name = var.core_resource_group_name
  irr_ws_resource_name_suffix  = local.workspace_resource_name_suffix
  irr_ws_resource_group_name   = azurerm_resource_group.ws.name
  irr_ws_location              = var.azure_location
  irr_vnet_id                  = module.network.vnet_id
  irr_services_subnet_id        = module.network.services_subnet_id
}
