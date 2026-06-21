locals {
  firewall_name        = "fw-${var.opentreid}"
  firewall_policy_name = "fw-policy-${var.opentreid}"

  firewall_is_basic = var.firewall_sku == "Basic"

  firewall_diagnostic_categories_enabled = [
    "AZFWApplicationRule",
    "AZFWApplicationRuleAggregation",
    "AZFWDnsProxy",
    "AZFWDnsQuery",
    "AZFWFatFlow",
    "AZFWFlowTrace",
    "AZFWIdpsSignature",
    "AZFWInternalFqdnResolutionFailure",
    "AZFWNatRule",
    "AZFWNatRuleAggregation",
    "AZFWNetworkRule",
    "AZFWNetworkRuleAggregation",
    "AZFWThreatIntel"
  ]
}
