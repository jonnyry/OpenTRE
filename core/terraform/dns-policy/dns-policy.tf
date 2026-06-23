resource "azapi_resource" "dnspolicy" {
  type      = "Microsoft.Network/dnsResolverPolicies@${local.dns_policy_azapi_ver}"
  parent_id = var.resource_group_id
  name      = "dnspol-${var.opentreid}"
  location  = var.location

  body = {
    properties = {

    }
  }
}

resource "azapi_resource" "domain_list_allow" {
  count     = local.dns_policy_num_rules
  type      = "Microsoft.Network/dnsResolverDomainLists@${local.dns_policy_azapi_ver}"
  parent_id = var.resource_group_id
  name      = "dl-allowed-${count.index + 1}"
  location  = var.location
  body = {
    properties = {
      domains : slice(local.dns_policy_allowed_domains, count.index * 100, min((count.index * 100) + 100, length(local.dns_policy_allowed_domains)))
    }
  }
}

resource "azapi_resource" "domain_list_all" {
  type      = "Microsoft.Network/dnsResolverDomainLists@${local.dns_policy_azapi_ver}"
  parent_id = var.resource_group_id
  name      = "dl-all"
  location  = var.location
  body = {
    properties = {
      domains : ["."]
    }
  }
}

resource "azapi_resource" "allow_rule" {
  type      = "Microsoft.Network/dnsResolverPolicies/dnsSecurityRules@${local.dns_policy_azapi_ver}"
  parent_id = azapi_resource.dnspolicy.id
  name      = "allow"
  location  = var.location

  body = {
    properties = {
      priority = 100
      action = {
        actionType = "Allow"
      }
      dnsResolverDomainLists = [for i in range(local.dns_policy_num_rules) : { id = azapi_resource.domain_list_allow[i].id }]
      dnsSecurityRuleState   = "Enabled"
    }
  }
}


resource "azapi_resource" "deny_rule" {
  type      = "Microsoft.Network/dnsResolverPolicies/dnsSecurityRules@${local.dns_policy_azapi_ver}"
  parent_id = azapi_resource.dnspolicy.id
  name      = "deny"
  location  = var.location

  body = {
    properties = {
      priority = 65000
      action = {
        actionType = "Block"
      }
      dnsResolverDomainLists = [
        {
          id = azapi_resource.domain_list_all.id
        }
      ]
      dnsSecurityRuleState = "Enabled"
    }
  }
}

resource "azapi_resource" "core_vnet_link" {
  type      = "Microsoft.Network/dnsResolverPolicies/virtualNetworkLinks@${local.dns_policy_azapi_ver}"
  parent_id = azapi_resource.dnspolicy.id
  name      = "core"
  location  = var.location
  body = {
    properties = {
      virtualNetwork = {
        id = var.core_vnet_id
      }
    }
  }
}

resource "azurerm_monitor_diagnostic_setting" "dns_policy" {
  name                       = "diagnostics"
  target_resource_id         = azapi_resource.dnspolicy.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "DnsResponse"
  }
  enabled_metric {
    category = "AllMetrics"
  }
}
