locals {
  storage_account_name          = lower(replace("sa-${var.opentreid}", "-", ""))
  storage_account_blob_pe_name  = "pe-blob-${local.storage_account_name}"
  storage_account_blob_psc_name = "psc-blob-${local.storage_account_name}"
  storage_account_file_pe_name  = "pe-file-${local.storage_account_name}"
  storage_account_file_psc_name = "psc-file-${local.storage_account_name}"

  mgmt_storage_account_blob_pe_name  = "pe-blob-sa${var.opentreid}mgmt"
  mgmt_storage_account_blob_psc_name = "psc-mgmt-sa${var.opentreid}mgmt"
}