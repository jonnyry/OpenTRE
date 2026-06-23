resource "azurerm_key_vault" "kv" {
  name                          = "kv-${var.opentreid}-${var.location}" # temporarily suffix with region
  tenant_id                     = var.tenant_id
  location                      = var.location
  resource_group_name           = var.resource_group_name
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  public_network_access_enabled = true

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  # create provisioner required due to https://github.com/hashicorp/terraform-provider-azurerm/issues/18970
  #
  provisioner "local-exec" {
    when    = create
    command = "az keyvault update --name ${azurerm_key_vault.kv.name} --public-network-access Enabled --default-action Deny --bypass AzureServices --output none"
  }
}

resource "azurerm_private_endpoint" "kvpe" {
  name                = "pe-kv-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.vault_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-kv-${var.opentreid}"
    private_connection_resource_id = azurerm_key_vault.kv.id
    is_manual_connection           = false
    subresource_names              = ["Vault"]
  }
}

resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "diagnostics-kv-${var.opentreid}"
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
