resource "azurerm_recovery_services_vault" "vault" {
  name                          = "arsv-${var.workspace_resource_name_suffix}"
  location                      = var.location
  resource_group_name           = var.ws_resource_group_name
  sku                           = "Standard"
  storage_mode_type             = "ZoneRedundant"
  public_network_access_enabled = true // todo add PE and disable this
}

resource "azurerm_backup_policy_vm" "vm_policy" {
  name                = "abp-vm-${var.workspace_resource_name_suffix}"
  resource_group_name = var.ws_resource_group_name
  recovery_vault_name = azurerm_recovery_services_vault.vault.name

  timezone = "UTC"

  backup {
    frequency = "Daily"
    time      = "22:00"
  }

  retention_daily {
    count = 14
  }

  retention_weekly {
    count    = 4
    weekdays = ["Sunday"]
  }

  retention_monthly {
    count    = 12
    weekdays = ["Monday"]
    weeks    = ["First"]
  }

  retention_yearly {
    count    = 2
    months   = ["December"]
    weekdays = ["Sunday"]
    weeks    = ["Last"]
  }

  depends_on = [
    azurerm_recovery_services_vault.vault
  ]
}

resource "azurerm_backup_policy_file_share" "file_share_policy" {
  name                = "abp-fs-${var.workspace_resource_name_suffix}"
  resource_group_name = var.ws_resource_group_name
  recovery_vault_name = azurerm_recovery_services_vault.vault.name

  timezone = "UTC"

  backup {
    frequency = "Daily"
    time      = "23:00"
  }

  retention_daily {
    count = 14
  }

  retention_weekly {
    count    = 4
    weekdays = ["Sunday"]
  }

  retention_monthly {
    count    = 12
    weekdays = ["Monday"]
    weeks    = ["First"]
  }

  retention_yearly {
    count    = 2
    months   = ["December"]
    weekdays = ["Sunday"]
    weeks    = ["Last"]
  }

  depends_on = [
    azurerm_recovery_services_vault.vault
  ]
}
