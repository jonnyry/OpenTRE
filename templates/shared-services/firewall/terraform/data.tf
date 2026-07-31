data "azurerm_ip_group" "referenced" {
  for_each = toset(distinct(flatten(
    [for collection in concat(var.network_rule_collections, var.rule_collections) :
      [for rule in collection.rules : try(rule.source_ip_groups_in_core, [])]
    ]
  )))
  name                = each.value
  resource_group_name = var.core_resource_group_name
}
