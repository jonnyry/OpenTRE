locals {
  resource_processor_version = replace(replace(replace(data.local_file.version.content, "__version__ = \"", ""), "\"", ""), "\n", "")

  # active_directory_endpoint = "https://login.microsoftonline.com"
  # microsoft_graph_endpoint  = "https://graph.microsoft.com"

  rp_bundle_values           = {}
  rp_bundle_values_all       = merge(var.rp_bundle_values, local.rp_bundle_values)
  rp_bundle_values_dic       = [for key in keys(local.rp_bundle_values_all) : "RP_BUNDLE_${key}=${local.rp_bundle_values_all[key]}"]
  rp_bundle_values_formatted = join("\n      ", local.rp_bundle_values_dic)
}
