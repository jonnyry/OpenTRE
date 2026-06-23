locals {
  dns_policy_allowed_domains = sort(distinct(concat(tolist(jsondecode(file("${path.module}/allowed-dns.json"))), var.allowed_dns)))
  dns_policy_num_rules       = floor((length(local.dns_policy_allowed_domains) + 100) / 100)
  dns_policy_azapi_ver       = "2023-07-01-preview"
}