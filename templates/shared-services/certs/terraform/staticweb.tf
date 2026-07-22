# See https://microsoft.github.io/AzureTRE/tre-developers/letsencrypt/
resource "azurerm_storage_account" "staticweb" {
  name                              = local.staticweb_storage_name
  resource_group_name               = data.azurerm_resource_group.rg.name
  location                          = data.azurerm_resource_group.rg.location
  account_kind                      = "StorageV2"
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  https_traffic_only_enabled        = true
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  public_network_access_enabled     = false
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
  }
}

resource "azurerm_storage_account_static_website" "staticweb_site" {
  storage_account_id = azurerm_storage_account.staticweb.id
  index_document     = "index.html"
  error_404_document = "404.html"

  depends_on = [azurerm_private_endpoint.blobpe, azurerm_private_endpoint.webpe]
}

resource "azurerm_role_assignment" "stgwriter" {
  scope                = azurerm_storage_account.staticweb.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_user_assigned_identity.resource_processor_vmss_id.principal_id
}

resource "azurerm_private_endpoint" "blobpe" {
  name                = "pe-blob-${local.staticweb_storage_name}"
  location            = azurerm_storage_account.staticweb.location
  resource_group_name = azurerm_storage_account.staticweb.resource_group_name
  subnet_id           = data.azurerm_subnet.sharedsubnet.id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-blob"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.blobcore.id]
  }

  private_service_connection {
    name                           = "psc-blob-${local.staticweb_storage_name}"
    private_connection_resource_id = azurerm_storage_account.staticweb.id
    is_manual_connection           = false
    subresource_names              = ["blob"]
  }
}

resource "azurerm_private_endpoint" "webpe" {
  name                = "pe-web-${local.staticweb_storage_name}"
  location            = azurerm_storage_account.staticweb.location
  resource_group_name = azurerm_storage_account.staticweb.resource_group_name
  subnet_id           = data.azurerm_subnet.sharedsubnet.id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-web"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.webcore.id]
  }

  private_service_connection {
    name                           = "psc-web-${local.staticweb_storage_name}"
    private_connection_resource_id = azurerm_storage_account.staticweb.id
    is_manual_connection           = false
    subresource_names              = ["web"]
  }
}
