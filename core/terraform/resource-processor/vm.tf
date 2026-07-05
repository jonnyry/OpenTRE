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

resource "azurerm_key_vault_secret" "resource_processor_vm_password" {
  name         = "resource-processor-vm-password"
  value        = random_password.password.result
  key_vault_id = var.key_vault_id
}

resource "azurerm_network_interface" "vm_nic" {
  name                = "nic-rp-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.resource_processor_subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "vm" {
  name                            = "vm-${var.opentreid}-resource-processor"
  location                        = var.location
  resource_group_name             = var.resource_group_name
  size                            = var.resource_processor_vm_size
  admin_username                  = "adminuser"
  disable_password_authentication = false
  admin_password                  = random_password.password.result
  custom_data                     = data.cloudinit_config.config.rendered
  encryption_at_host_enabled      = true
  network_interface_ids           = [azurerm_network_interface.vm_nic.id]
  secure_boot_enabled             = true
  vtpm_enabled                    = true

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.vm_msi.id]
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
}

resource "azurerm_private_endpoint" "mgmtblobpe" {
  name                = "pe-mgmt-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.mgmt_resource_group_name
  subnet_id           = var.resource_processor_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group-blobcore"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-mgmt-${var.opentreid}"
    private_connection_resource_id = var.mgmt_storage_account_id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}
