data "azurerm_container_registry" "mgmt_acr" {
  name                = var.acr_name
  resource_group_name = var.deploy_resource_group_name
}

data "local_file" "airlock_processor_version" {
  filename = "${path.root}/../../services/airlock-processor/_version.py"
}