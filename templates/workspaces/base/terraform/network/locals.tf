locals {
  vnet_subnets                   = cidrsubnets(var.address_spaces[0], 1, 1)
  services_subnet_address_prefix = local.vnet_subnets[0]
  webapps_subnet_address_prefix  = local.vnet_subnets[1]
}
