resource "azurerm_private_dns_zone_virtual_network_link" "azurewebsites" {
  name                  = "azurewebsites-link-${azurerm_virtual_network.ws.name}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.azurewebsites.name
  virtual_network_id    = azurerm_virtual_network.ws.id
  registration_enabled  = false
}

resource "azurerm_private_dns_zone_virtual_network_link" "filecorelink" {
  name                  = "filecorelink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.filecore.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "blobcorelink" {
  name                  = "blobcorelink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.blobcore.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "dfscorelink" {
  name                  = "dfscorelink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.dfscore.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "vaultcorelink" {
  name                  = "vaultcorelink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.vaultcore.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azurecrlink" {
  name                  = "azurecrlink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.azurecr.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuremllink" {
  name                  = "azuremllink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.azureml.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuremlcertlink" {
  name                  = "azuremlcertlink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.azuremlcert.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "healthlink" {
  name                  = "healthlink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.health.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "dicomlink" {
  name                  = "dicomlink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.dicom.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "notebookslink" {
  name                  = "notebookslink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.notebooks.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "mysqllink" {
  name                  = "mysqllink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.mysql.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgreslink" {
  name                  = "postgreslink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.postgres.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuresqllink" {
  name                  = "azuresqllink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.azuresql.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "nexuslink" {
  name                  = "nexuslink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.nexus.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "databrickslink" {
  name                  = "databrickslink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.databricks.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "openailink" {
  name                  = "openailink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.openai.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "cognitveserviceslink" {
  name                  = "cognitiveserviceslink-${var.workspace_resource_name_suffix}"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.cognitiveservices.name
  virtual_network_id    = azurerm_virtual_network.ws.id
}
