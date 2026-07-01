locals {
  address_spaces                 = jsondecode(base64decode(var.address_spaces))
  vnet_subnets                   = cidrsubnets(local.address_spaces[0], 1, 1)
  services_subnet_address_prefix = local.vnet_subnets[0]
  webapps_subnet_address_prefix  = local.vnet_subnets[1]
}
