variable "core_resource_group_name" {
  type = string
}
variable "firewall_policy_id" {
  type = string
}
variable "rule_collections" {
  type = list(any)
}
variable "network_rule_collections" {
  type = list(any)
}
