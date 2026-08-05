resource "azurerm_network_interface" "nexus" {
  name                = "nic-nexus-${var.tre_id}"
  location            = data.azurerm_resource_group.rg.location
  resource_group_name = var.core_resource_group_name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = data.azurerm_subnet.shared.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_private_dns_zone_virtual_network_link" "nexus_core_vnet" {
  name                  = "nexuslink-core"
  resource_group_name   = var.core_resource_group_name
  private_dns_zone_name = data.azurerm_private_dns_zone.nexus.name
  virtual_network_id    = data.azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_a_record" "nexus_vm" {
  name                = "@"
  zone_name           = data.azurerm_private_dns_zone.nexus.name
  resource_group_name = var.core_resource_group_name
  ttl                 = 300
  records             = [azurerm_linux_virtual_machine.nexus.private_ip_address]
}

resource "random_password" "nexus_vm_password" {
  length           = 16
  lower            = true
  min_lower        = 1
  upper            = true
  min_upper        = 1
  numeric          = true
  min_numeric      = 1
  special          = true
  min_special      = 1
  override_special = "_%@"
}

resource "random_password" "nexus_admin_password" {
  length           = 16
  lower            = true
  min_lower        = 1
  upper            = true
  min_upper        = 1
  numeric          = true
  min_numeric      = 1
  special          = true
  min_special      = 1
  override_special = "_%"
}

resource "azurerm_key_vault_secret" "nexus_vm_password" {
  name         = "nexus-vm-password"
  value        = random_password.nexus_vm_password.result
  key_vault_id = data.azurerm_key_vault.kv.id
}

resource "azurerm_key_vault_secret" "nexus_admin_password" {
  name         = "nexus-admin-password"
  value        = random_password.nexus_admin_password.result
  key_vault_id = data.azurerm_key_vault.kv.id
}


resource "azurerm_linux_virtual_machine" "nexus" {
  name                            = "vm-nexus-${var.tre_id}"
  resource_group_name             = var.core_resource_group_name
  location                        = data.azurerm_resource_group.rg.location
  network_interface_ids           = [azurerm_network_interface.nexus.id]
  size                            = var.vm_size
  disable_password_authentication = false
  admin_username                  = "adminuser"
  admin_password                  = random_password.nexus_vm_password.result
  encryption_at_host_enabled      = true
  secure_boot_enabled             = true
  vtpm_enabled                    = true

  custom_data = data.cloudinit_config.nexus_config.rendered

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    name                 = "osdisk-vm-nexus-${var.tre_id}"
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 64
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.nexus_msi.id]
  }

  boot_diagnostics {
    storage_account_uri = data.azurerm_storage_account.nexus.primary_blob_endpoint
  }

  depends_on = [
    azurerm_role_assignment.keyvault_nexus_role
  ]

  connection {
    type     = "ssh"
    host     = azurerm_network_interface.nexus.private_ip_address
    user     = "adminuser"
    password = random_password.nexus_vm_password.result
    agent    = false
    timeout  = "10m"
  }

  lifecycle {
    ignore_changes = [custom_data]
  }
}

resource "azurerm_virtual_machine_extension" "keyvault" {
  virtual_machine_id         = azurerm_linux_virtual_machine.nexus.id
  name                       = "${azurerm_linux_virtual_machine.nexus.name}-KeyVault"
  publisher                  = "Microsoft.Azure.KeyVault"
  type                       = "KeyVaultForLinux"
  type_handler_version       = "3.5"
  auto_upgrade_minor_version = true

  settings = jsonencode({
    "secretsManagementSettings" : {
      "pollingIntervalInS" : "3600",
      "requireInitialSync" : true,
      "observedCertificates" : [
        data.azurerm_key_vault_certificate.nexus_cert.versionless_secret_id
      ]
    }
    "authenticationSettings" : {
      "ndpoint" : "http://169.254.169.254/metadata/identity",
      "msiClientId" : azurerm_user_assigned_identity.nexus_msi.client_id
    }
  })
}

resource "azurerm_virtual_machine_extension" "cloud_init_wait" {
  virtual_machine_id         = azurerm_linux_virtual_machine.nexus.id
  name                       = "${azurerm_linux_virtual_machine.nexus.name}-CloudInitWait"
  publisher                  = "Microsoft.Azure.Extensions"
  type                       = "CustomScript"
  type_handler_version       = "2.1"
  auto_upgrade_minor_version = true

  protected_settings = jsonencode({
    "commandToExecute" : "cloud-init status --wait && cloud-init status | grep -q 'status: done' || (echo 'Cloud-init failed'; exit 1)"
  })

  depends_on = [
    azurerm_virtual_machine_extension.keyvault
  ]

  timeouts {
    create = "30m"
  }
}

resource "azurerm_virtual_machine_run_command" "configure_nexus_repos" {
  virtual_machine_id = azurerm_linux_virtual_machine.nexus.id
  name               = "ConfigureNexusRepos"
  location           = data.azurerm_resource_group.rg.location

  source {
    script = local.configure_nexus_repos_content
  }

  depends_on = [
    azurerm_virtual_machine_extension.cloud_init_wait
  ]

  timeouts {
    create = "30m"
    update = "30m"
  }
}
