resource "random_password" "password" {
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

resource "azurerm_key_vault_secret" "resource_processor_vmss_password" {
  name         = "resource-processor-vmss-password"
  value        = random_password.password.result
  key_vault_id = var.key_vault_id
}


resource "azurerm_linux_virtual_machine_scale_set" "vm_linux" {
  name                            = "vmss-resource-processor-${var.opentreid}"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  sku                             = var.resource_processor_vmss_sku
  instances                       = 1
  admin_username                  = "adminuser"
  disable_password_authentication = false
  admin_password                  = random_password.password.result
  custom_data                     = data.cloudinit_config.config.rendered
  encryption_at_host_enabled      = true
  upgrade_mode                    = "Automatic"
  secure_boot_enabled             = true
  vtpm_enabled                    = true

  extension {
    auto_upgrade_minor_version = true
    automatic_upgrade_enabled  = false
    name                       = "healthRepairExtension"
    provision_after_extensions = []
    publisher                  = "Microsoft.ManagedServices"
    type                       = "ApplicationHealthLinux"
    type_handler_version       = "1.0"

    settings = jsonencode(
      {
        port        = 8080
        protocol    = "http"
        requestPath = "/health"
      }
    )
  }

  automatic_os_upgrade_policy {
    automatic_rollback_enabled   = true
    automatic_os_upgrade_enabled = true
  }

  rolling_upgrade_policy {
    max_batch_instance_percent              = 100
    max_unhealthy_instance_percent          = 100
    max_unhealthy_upgraded_instance_percent = 100
    pause_time_between_batches              = "PT1M"
  }

  automatic_instance_repair {
    enabled      = true
    grace_period = "PT10M"
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.vmss_msi.id]
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    storage_account_type = "StandardSSD_LRS"
    caching              = "ReadWrite"
    disk_size_gb         = 64
  }

  network_interface {
    name    = "nic1"
    primary = true

    ip_configuration {
      name      = "internal"
      primary   = true
      subnet_id = var.resource_processor_subnet_id
    }
  }
}

# CustomData (e.g. image tag to run) changes will only take affect after vmss instances are reimaged.
# https://docs.microsoft.com/en-us/azure/virtual-machines/custom-data#can-i-update-custom-data-after-the-vm-has-been-created
resource "terraform_data" "vm_linux_reimage" {
  provisioner "local-exec" {
    command = "az vmss reimage --name ${azurerm_linux_virtual_machine_scale_set.vm_linux.name} --resource-group ${var.resource_group_name}"
  }

  triggers_replace = [
    azurerm_linux_virtual_machine_scale_set.vm_linux.custom_data
  ]

  depends_on = [
    azurerm_linux_virtual_machine_scale_set.vm_linux
  ]
}
