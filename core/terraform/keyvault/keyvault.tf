resource "azurerm_key_vault" "kv" {
  name                          = var.core_keyvault_name
  tenant_id                     = var.tenant_id
  location                      = var.location
  resource_group_name           = var.resource_group_name
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  public_network_access_enabled = true

  network_acls {
    default_action = "Allow"    // this is updated by az-kv-add-network-exception.sh outside of TF
    bypass         = "AzureServices"
  }

  # create provisioner required due to https://github.com/hashicorp/terraform-provider-azurerm/issues/18970
  #
  provisioner "local-exec" {
    when    = create
    command = "az keyvault update --name ${azurerm_key_vault.kv.name} --public-network-access Enabled --default-action Allow --bypass AzureServices --output none"
  }
}

resource "azurerm_private_endpoint" "kvpe" {
  name                = local.key_vault_private_endpoint_name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.vault_core_dns_zone_id]
  }

  private_service_connection {
    name                           = local.key_vault_private_service_connection_name
    private_connection_resource_id = azurerm_key_vault.kv.id
    is_manual_connection           = false
    subresource_names              = ["Vault"]
  }
}

resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = local.key_vault_diagnostic_setting_name
  target_resource_id         = azurerm_key_vault.kv.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AuditEvent"
  }

  enabled_log {
    category = "AzurePolicyEvaluationDetails"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}
