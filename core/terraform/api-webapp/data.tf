data "local_file" "api_app_version" {
  filename = "${path.root}/../../services/api/_version.py"
}

data "azurerm_subscription" "subscription" {
  subscription_id = var.subscription_id
}
