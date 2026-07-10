locals {
  api_driven_application_rule_collection = jsondecode(base64decode(var.rule_collections))
  api_driven_network_rule_collection     = jsondecode(base64decode(var.network_rule_collections))
}
