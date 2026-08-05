resource "azurerm_public_ip" "appgwpip" {
  name                = "pip-${var.app_gateway_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = var.opentreid

  lifecycle {
    ignore_changes = [ip_tags, zones]
  }
}

resource "azurerm_user_assigned_identity" "agw_id" {
  resource_group_name = var.resource_group_name
  location            = var.location
  isolation_scope     = "Regional"
  name                = "id-${var.app_gateway_name}"
}

resource "azurerm_application_gateway" "agw" {
  name                = var.app_gateway_name
  resource_group_name = var.resource_group_name
  location            = var.location

  sku {
    name     = coalesce(var.app_gateway_sku, "Standard_v2")
    tier     = coalesce(var.app_gateway_sku, "Standard_v2")
    capacity = 1
  }

  firewall_policy_id = local.is_waf_sku ? azurerm_web_application_firewall_policy.waf.id : null

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.agw_id.id]
  }

  gateway_ip_configuration {
    name      = "gateway-ip-configuration"
    subnet_id = var.app_gw_subnet_id
  }

  frontend_port {
    name = local.insecure_frontend_port_name
    port = 80
  }

  frontend_port {
    name = local.secure_frontend_port_name
    port = 443
  }

  frontend_ip_configuration {
    name                 = local.frontend_ip_configuration_name
    public_ip_address_id = azurerm_public_ip.appgwpip.id
  }

  ssl_certificate {
    name                = local.certificate_name
    key_vault_secret_id = azurerm_key_vault_certificate.tlscert.secret_id
  }

  ssl_policy {
    policy_type          = "CustomV2"
    min_protocol_version = "TLSv1_2"
    cipher_suites = [
      "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
      "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"
    ]
  }

  backend_address_pool {
    name  = local.staticweb_backend_pool_name
    fqdns = [azurerm_storage_account.staticweb.primary_web_host]
  }

  backend_address_pool {
    name  = local.api_backend_pool_name
    fqdns = [var.api_fqdn]
  }

  backend_http_settings {
    name                                = local.api_http_setting_name
    cookie_based_affinity               = "Disabled"
    port                                = 443
    protocol                            = "Https"
    request_timeout                     = 60
    pick_host_name_from_backend_address = true
    probe_name                          = local.api_probe_name
  }

  backend_http_settings {
    name                                = local.staticweb_http_setting_name
    cookie_based_affinity               = "Disabled"
    port                                = 443
    protocol                            = "Https"
    request_timeout                     = 60
    pick_host_name_from_backend_address = true
  }

  probe {
    name                                      = local.api_probe_name
    pick_host_name_from_backend_http_settings = true
    interval                                  = 15
    protocol                                  = "Https"
    # Use the /api/ping endpoint to verify that we can connect to the API
    # This still allows the richer information from /api/health to be queried
    # in the event of a component being unavailable
    # It also avoids incurring the Azure Management API calls to resource processor
    # when not needed (which can cause throttling)
    path                = "/api/ping"
    timeout             = "15"
    unhealthy_threshold = "3"

    match {
      status_code = [
        "200-399"
      ]
    }
  }

  http_listener {
    name                           = local.secure_listener_name
    frontend_ip_configuration_name = local.frontend_ip_configuration_name
    frontend_port_name             = local.secure_frontend_port_name
    protocol                       = "Https"
    ssl_certificate_name           = local.certificate_name
  }

  http_listener {
    name                           = local.insecure_listener_name
    frontend_ip_configuration_name = local.frontend_ip_configuration_name
    frontend_port_name             = local.insecure_frontend_port_name
    protocol                       = "Http"
  }

  request_routing_rule {
    name               = local.request_routing_rule_name
    rule_type          = "PathBasedRouting"
    http_listener_name = local.secure_listener_name
    url_path_map_name  = local.app_path_map_name
    priority           = 100
  }

  request_routing_rule {
    name               = local.redirect_request_routing_rule_name
    rule_type          = "PathBasedRouting"
    http_listener_name = local.insecure_listener_name
    url_path_map_name  = local.redirect_path_map_name
    priority           = 10
  }

  rewrite_rule_set {
    name = "security-headers-rewrite-rule"

    rewrite_rule {
      name          = "Strict-Transport-Security"
      rule_sequence = 100

      response_header_configuration {
        header_name  = "Strict-Transport-Security"
        header_value = "max-age=31536000; includeSubDomains"
      }
    }

    rewrite_rule {
      name          = "X-Content-Type-Options"
      rule_sequence = 110

      response_header_configuration {
        header_name  = "X-Content-Type-Options"
        header_value = "nosniff"
      }
    }
  }

  url_path_map {
    name                               = local.app_path_map_name
    default_backend_address_pool_name  = local.staticweb_backend_pool_name
    default_backend_http_settings_name = local.staticweb_http_setting_name
    default_rewrite_rule_set_name      = "security-headers-rewrite-rule"

    path_rule {
      name                       = "api"
      paths                      = ["/api/*", "/openapi.json"]
      backend_address_pool_name  = local.api_backend_pool_name
      backend_http_settings_name = local.api_http_setting_name
      rewrite_rule_set_name      = "security-headers-rewrite-rule"
    }

  }

  url_path_map {
    name                                = local.redirect_path_map_name
    default_redirect_configuration_name = local.redirect_configuration_name

    path_rule {
      name                       = "acme"
      paths                      = ["/.well-known/acme-challenge/*"]
      backend_address_pool_name  = local.staticweb_backend_pool_name
      backend_http_settings_name = local.staticweb_http_setting_name
    }
  }

  redirect_configuration {
    name                 = local.redirect_configuration_name
    redirect_type        = "Permanent"
    target_listener_name = local.secure_listener_name
    include_path         = true
    include_query_string = true
  }

  # ssl_certificate: we don't want Terraform to revert certificate cycle changes. We assume the certificate will be renewed in keyvault.
  lifecycle {
    ignore_changes = [ssl_certificate]
  }
}

resource "azurerm_web_application_firewall_policy" "waf" {
  name                = "wafpolicy-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location

  policy_settings {
    enabled = true
    mode    = "Detection"
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = 3.2
    }
  }

  // once created ignore policy_settings and rulesets allow to be managed outside of here
  lifecycle {
    enabled        = local.is_waf_sku
    ignore_changes = [policy_settings, managed_rules]
  }

  // terraform doesn't handle the downgrade from WAF_v2 > Standard_v2 SKU, this is required to detach the policy from the app gateway before deletion of the policy
  provisioner "local-exec" {
    when    = destroy
    command = <<EOT
          APP_GATEWAY_ID=$(az network application-gateway waf-policy show --name ${self.name} --resource-group ${self.resource_group_name} --query applicationGateways[0].id --output tsv)
          az network application-gateway update --ids $APP_GATEWAY_ID --set firewallPolicy=null --set sku.name=Standard_v2 --set sku.tier=Standard_v2
        EOT
  }
}

resource "azurerm_monitor_diagnostic_setting" "agw" {
  name                       = "diagnostics-${var.app_gateway_name}"
  target_resource_id         = azurerm_application_gateway.agw.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "ApplicationGatewayAccessLog"
  }

  enabled_log {
    category = "ApplicationGatewayPerformanceLog"
  }

  enabled_log {
    category = "ApplicationGatewayFirewallLog"
  }

  enabled_metric {
    category = "AllMetrics"
  }

  lifecycle {
    ignore_changes = [log_analytics_destination_type]
  }
}

