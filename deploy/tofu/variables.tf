variable "opentreid" {
  type = string
  validation {
    condition     = length(var.opentreid) > 0
    error_message = "opentreid must not be empty."
  }
}

variable "azure_location" {
  type = string
  validation {
    condition     = length(var.azure_location) > 0
    error_message = "azure_location must not be empty."
  }
}

variable "azure_subscription_id" {
  type = string
  validation {
    condition     = length(var.azure_subscription_id) > 0
    error_message = "azure_subscription_id must not be empty."
  }
}

variable "deploy_resource_group_name" {
  type = string
  validation {
    condition     = length(var.deploy_resource_group_name) > 0
    error_message = "deploy_resource_group_name must not be empty."
  }
}

variable "deploy_storage_account_name" {
  type = string
  validation {
    condition     = length(var.deploy_storage_account_name) > 0
    error_message = "deploy_storage_account_name must not be empty."
  }
}

variable "deploy_tfstate_container_name" {
  type = string
  validation {
    condition     = length(var.deploy_tfstate_container_name) > 0
    error_message = "deploy_tfstate_container_name must not be empty."
  }
}

variable "acr_name" {
  type = string
  validation {
    condition     = length(var.acr_name) > 0
    error_message = "acr_name must not be empty."
  }
}
