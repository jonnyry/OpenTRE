resource "azurerm_network_interface" "internal" {
  name                = local.vm_nic_name
  location            = data.azurerm_resource_group.ws.location
  resource_group_name = data.azurerm_resource_group.ws.name

  ip_configuration {
    name                          = "primary"
    subnet_id                     = data.azurerm_subnet.services.id
    private_ip_address_allocation = "Dynamic"
  }
}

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

resource "azurerm_linux_virtual_machine" "linuxvm" {
  name                            = local.vm_name
  location                        = data.azurerm_resource_group.ws.location
  resource_group_name             = data.azurerm_resource_group.ws.name
  network_interface_ids           = [azurerm_network_interface.internal.id]
  size                            = local.vm_sizes[var.vm_size]
  disable_password_authentication = false
  admin_username                  = local.admin_username
  admin_password                  = random_password.password.result
  encryption_at_host_enabled      = true
  secure_boot_enabled             = local.secure_boot_enabled
  vtpm_enabled                    = local.vtpm_enabled

  custom_data = data.cloudinit_config.config.rendered

  source_image_id = local.selected_image_source_id

  dynamic "source_image_reference" {
    for_each = local.selected_image_source_refs
    content {
      publisher = source_image_reference.value["publisher"]
      offer     = source_image_reference.value["offer"]
      sku       = source_image_reference.value["sku"]
      version   = source_image_reference.value["version"]
    }
  }

  os_disk {
    name                 = "osdisk-${local.vm_name}"
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  identity {
    type = "SystemAssigned"
  }

  lifecycle { ignore_changes = [admin_username, custom_data, os_disk[0].storage_account_type] }
}

resource "azurerm_virtual_machine_extension" "cloud_init_wait" {
  virtual_machine_id         = azurerm_linux_virtual_machine.linuxvm.id
  name                       = "${azurerm_linux_virtual_machine.linuxvm.name}-CloudInitWait"
  publisher                  = "Microsoft.Azure.Extensions"
  type                       = "CustomScript"
  type_handler_version       = "2.1"
  auto_upgrade_minor_version = true

  protected_settings = jsonencode({
    "commandToExecute" : "cloud-init status --wait && cloud-init status | grep -q 'status: done' || (echo 'Cloud-init failed'; exit 1)"
  })

  timeouts {
    create = "30m"
  }
}

resource "azurerm_key_vault_secret" "linuxvm_password" {
  name         = local.kv_secret_name_vm_password
  value        = "${local.admin_username}\n${random_password.password.result}"
  key_vault_id = data.azurerm_key_vault.ws_keyvault.id
}

resource "azurerm_dev_test_global_vm_shutdown_schedule" "shutdown_schedule" {
  count = var.enable_shutdown_schedule ? 1 : 0

  location              = data.azurerm_resource_group.ws.location
  virtual_machine_id    = azurerm_linux_virtual_machine.linuxvm.id
  daily_recurrence_time = var.shutdown_time
  timezone              = var.shutdown_timezone
  enabled               = var.enable_shutdown_schedule
  notification_settings {
    enabled = false
  }
}
