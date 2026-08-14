resource "azurerm_private_dns_zone_virtual_network_link" "azurewebsites" {
  name                 = "azurewebsites-link-${azurerm_virtual_network.ws.name}"
  private_dns_zone_id  = data.azurerm_private_dns_zone.azurewebsites.id
  virtual_network_id   = azurerm_virtual_network.ws.id
  registration_enabled = false
}

resource "azurerm_private_dns_zone_virtual_network_link" "filecorelink" {
  name                = "filecorelink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.filecore.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "blobcorelink" {
  name                = "blobcorelink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.blobcore.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "dfscorelink" {
  name                = "dfscorelink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.dfscore.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "vaultcorelink" {
  name                = "vaultcorelink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.vaultcore.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azurecrlink" {
  name                = "azurecrlink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.azurecr.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuremllink" {
  name                = "azuremllink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.azureml.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuremlcertlink" {
  name                = "azuremlcertlink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.azuremlcert.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "healthlink" {
  name                = "healthlink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.health.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "dicomlink" {
  name                = "dicomlink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.dicom.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "notebookslink" {
  name                = "notebookslink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.notebooks.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "mysqllink" {
  name                = "mysqllink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.mysql.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgreslink" {
  name                = "postgreslink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.postgres.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuresqllink" {
  name                = "azuresqllink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.azuresql.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "nexuslink" {
  name                = "nexuslink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.nexus.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "databrickslink" {
  name                = "databrickslink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.databricks.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "openailink" {
  name                = "openailink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.openai.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}

resource "azurerm_private_dns_zone_virtual_network_link" "cognitveserviceslink" {
  name                = "cognitiveserviceslink-${var.workspace_resource_name_suffix}"
  private_dns_zone_id = data.azurerm_private_dns_zone.cognitiveservices.id
  virtual_network_id  = azurerm_virtual_network.ws.id
}
