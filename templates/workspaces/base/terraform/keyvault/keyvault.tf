resource "azurerm_key_vault" "kv" {
  name                          = lower("kv-${substr(var.workspace_resource_name_suffix, -20, -1)}")
  location                      = var.location
  resource_group_name           = var.ws_resource_group_name
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  tenant_id                     = var.azure_tenant_id
  public_network_access_enabled = true

  network_acls {
    bypass         = "AzureServices"
    default_action = "Deny"
  }
}

resource "azurerm_private_endpoint" "kvpe" {
  name                = "kvpe-${var.workspace_resource_name_suffix}"
  location            = var.location
  resource_group_name = var.ws_resource_group_name
  subnet_id           = var.services_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.vaultcore_dns_zone_id]
  }

  private_service_connection {
    name                           = "kvpescv-${var.workspace_resource_name_suffix}"
    private_connection_resource_id = azurerm_key_vault.kv.id
    is_manual_connection           = false
    subresource_names              = ["Vault"]
  }
}

resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "diag-${azurerm_key_vault.kv.name}"
  target_resource_id         = azurerm_key_vault.kv.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = ["AuditEvent", "AzurePolicyEvaluationDetails"]
    content {
      category = enabled_log.value
    }
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_role_assignment" "keyvault_resourceprocessor_ws_role" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = data.azurerm_user_assigned_identity.resource_processor_vmss_id.principal_id
}

resource "terraform_data" "wait_for_dns_vault" {
  provisioner "local-exec" {
    command    = "bash -c \"sleep 120s\""
    on_failure = fail
  }

  triggers_replace = [
    azurerm_private_endpoint.kvpe.private_service_connection[0].private_ip_address # only wait on new/changed private IP address
  ]

  depends_on = [azurerm_private_endpoint.kvpe]
}
