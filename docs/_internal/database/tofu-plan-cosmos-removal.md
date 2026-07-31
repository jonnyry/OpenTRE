OpenTofu used the selected providers to generate the following execution plan. Resource actions are indicated with the following symbols:
  ~ update in-place (current -> planned)
  - destroy

OpenTofu will perform the following actions:

  # module.api-webapp.azurerm_cosmosdb_sql_role_assignment.tre_db_contributor will be destroyed
  # (because azurerm_cosmosdb_sql_role_assignment.tre_db_contributor is not in configuration)
  - resource "azurerm_cosmosdb_sql_role_assignment" "tre_db_contributor" {
      - account_name        = "cosmos-opentre" -> null
      - id                  = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/sqlRoleAssignments/e4eb00b1-f6bb-0f6d-de98-dfbf82787bc9" -> null
      - name                = "e4eb00b1-f6bb-0f6d-de98-dfbf82787bc9" -> null
      - principal_id        = "7abeb6d0-2a2b-4f09-8a7e-b3a87446c411" -> null
      - resource_group_name = "rg-opentre" -> null
      - role_definition_id  = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002" -> null
      - scope               = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre" -> null
    }

  # module.api-webapp.azurerm_linux_web_app.api will be updated in-place
  ~ resource "azurerm_linux_web_app" "api" {
      ~ app_settings                                   = {
          - "COSMOSDB_ACCOUNT_NAME"                          = "cosmos-opentre" -> null
          + "OPENTRE_DB_NAME"                                = "opentre"
          + "POSTGRES_FQDN"                                  = "psql-opentre.postgres.database.azure.com"
          + "REQUIRED_SCHEMA_VERSION"                        = "00003"
          - "STATE_STORE_ENDPOINT"                           = "https://cosmos-opentre.documents.azure.com:443/" -> null
            # (33 unchanged elements hidden)
        }
        id                                             = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Web/sites/api-opentre"
        name                                           = "api-opentre"
        tags                                           = {}
        # (23 unchanged attributes hidden)

        # (4 unchanged blocks hidden)
    }

  # module.api-webapp.azurerm_role_assignment.cosmos_contributor will be destroyed
  # (because azurerm_role_assignment.cosmos_contributor is not in configuration)
  - resource "azurerm_role_assignment" "cosmos_contributor" {
      - id                   = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/providers/Microsoft.Authorization/roleAssignments/7e2bfece-5204-6a06-3812-387c30c2cc37" -> null
      - name                 = "7e2bfece-5204-6a06-3812-387c30c2cc37" -> null
      - principal_id         = "7abeb6d0-2a2b-4f09-8a7e-b3a87446c411" -> null
      - principal_type       = "ServicePrincipal" -> null
      - role_definition_id   = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c" -> null
      - role_definition_name = "Contributor" -> null
      - scope                = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre" -> null
    }

  # module.cosmos.azurerm_cosmosdb_account.tre_db_account will be destroyed
  # (because azurerm_cosmosdb_account.tre_db_account is not in configuration)
  - resource "azurerm_cosmosdb_account" "tre_db_account" {
      - access_key_metadata_writes_enabled       = true -> null
      - analytical_storage_enabled               = false -> null
      - automatic_failover_enabled               = false -> null
      - burst_capacity_enabled                   = false -> null
      - default_identity_type                    = "FirstPartyIdentity" -> null
      - endpoint                                 = "https://cosmos-opentre.documents.azure.com:443/" -> null
      - free_tier_enabled                        = false -> null
      - id                                       = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre" -> null
      - ip_range_filter                          = [
          - "13.88.56.148",
          - "13.91.105.215",
          - "4.210.172.107",
          - "40.91.218.243",
        ] -> null
      - is_virtual_network_filter_enabled        = false -> null
      - kind                                     = "GlobalDocumentDB" -> null
      - local_authentication_disabled            = true -> null
      - local_authentication_enabled             = false -> null
      - location                                 = "francecentral" -> null
      - minimal_tls_version                      = "Tls12" -> null
      - multiple_write_locations_enabled         = false -> null
      - name                                     = "cosmos-opentre" -> null
      - network_acl_bypass_for_azure_services    = false -> null
      - network_acl_bypass_ids                   = [] -> null
      - offer_type                               = "Standard" -> null
      - partition_merge_enabled                  = false -> null
      - primary_key                              = (sensitive value) -> null
      - primary_readonly_key                     = (sensitive value) -> null
      - primary_readonly_sql_connection_string   = (sensitive value) -> null
      - primary_sql_connection_string            = (sensitive value) -> null
      - public_network_access_enabled            = false -> null
      - read_endpoints                           = [
          - "https://cosmos-opentre-francecentral.documents.azure.com:443/",
        ] -> null
      - resource_group_name                      = "rg-opentre" -> null
      - secondary_key                            = (sensitive value) -> null
      - secondary_readonly_key                   = (sensitive value) -> null
      - secondary_readonly_sql_connection_string = (sensitive value) -> null
      - secondary_sql_connection_string          = (sensitive value) -> null
      - tags                                     = {} -> null
      - write_endpoints                          = [
          - "https://cosmos-opentre-francecentral.documents.azure.com:443/",
        ] -> null

      - analytical_storage {
          - schema_type = "WellDefined" -> null
        }

      - backup {
          - interval_in_minutes = 240 -> null
          - retention_in_hours  = 8 -> null
          - storage_redundancy  = "Geo" -> null
          - type                = "Periodic" -> null
        }

      - capabilities {
          - name = "EnableServerless" -> null
        }

      - consistency_policy {
          - consistency_level       = "BoundedStaleness" -> null
          - max_interval_in_seconds = 10 -> null
          - max_staleness_prefix    = 200 -> null
        }

      - geo_location {
          - failover_priority = 0 -> null
          - id                = "cosmos-opentre-francecentral" -> null
          - location          = "francecentral" -> null
          - zone_redundant    = false -> null
        }
    }

  # module.cosmos.azurerm_cosmosdb_sql_database.tre_db will be destroyed
  # (because azurerm_cosmosdb_sql_database.tre_db is not in configuration)
  - resource "azurerm_cosmosdb_sql_database" "tre_db" {
      - account_name        = "cosmos-opentre" -> null
      - id                  = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/sqlDatabases/AzureTRE" -> null
      - name                = "AzureTRE" -> null
      - resource_group_name = "rg-opentre" -> null
    }

  # module.cosmos.azurerm_management_lock.tre_db will be destroyed
  # (because azurerm_management_lock.tre_db is not in configuration)
  - resource "azurerm_management_lock" "tre_db" {
      - id         = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/sqlDatabases/AzureTRE/providers/Microsoft.Authorization/locks/tre-db-lock" -> null
      - lock_level = "CanNotDelete" -> null
      - name       = "tre-db-lock" -> null
      - notes      = "Locked to prevent accidental deletion" -> null
      - scope      = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre/sqlDatabases/AzureTRE" -> null
    }

  # module.cosmos.azurerm_private_endpoint.sspe will be destroyed
  # (because azurerm_private_endpoint.sspe is not in configuration)
  - resource "azurerm_private_endpoint" "sspe" {
      - custom_dns_configs       = [] -> null
      - id                       = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateEndpoints/pe-sql-cosmos-opentre" -> null
      - location                 = "francecentral" -> null
      - name                     = "pe-sql-cosmos-opentre" -> null
      - network_interface        = [
          - {
              - id   = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/networkInterfaces/pe-sql-cosmos-opentre.nic.03dcb30f-6389-4009-91f9-67f778144c4d"
              - name = "pe-sql-cosmos-opentre.nic.03dcb30f-6389-4009-91f9-67f778144c4d"
            },
        ] -> null
      - private_dns_zone_configs = [
          - {
              - id                  = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateEndpoints/pe-sql-cosmos-opentre/privateDnsZoneGroups/private-dns-zone-group/privateDnsZoneConfigs/privatelink.documents.azure.com"
              - name                = "privatelink.documents.azure.com"
              - private_dns_zone_id = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"
              - record_sets         = [
                  - {
                      - fqdn         = "cosmos-opentre.privatelink.documents.azure.com"
                      - ip_addresses = [
                          - "10.1.1.9",
                        ]
                      - name         = "cosmos-opentre"
                      - ttl          = 10
                      - type         = "A"
                    },
                  - {
                      - fqdn         = "cosmos-opentre-francecentral.privatelink.documents.azure.com"
                      - ip_addresses = [
                          - "10.1.1.10",
                        ]
                      - name         = "cosmos-opentre-francecentral"
                      - ttl          = 10
                      - type         = "A"
                    },
                ]
            },
        ] -> null
      - resource_group_name      = "rg-opentre" -> null
      - subnet_id                = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/virtualNetworks/vnet-opentre/subnets/SharedSubnet" -> null
      - tags                     = {} -> null

      - private_dns_zone_group {
          - id                   = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateEndpoints/pe-sql-cosmos-opentre/privateDnsZoneGroups/private-dns-zone-group" -> null
          - name                 = "private-dns-zone-group" -> null
          - private_dns_zone_ids = [
              - "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com",
            ] -> null
        }

      - private_service_connection {
          - is_manual_connection           = false -> null
          - name                           = "psc-sql-cosmos-opentre" -> null
          - private_connection_resource_id = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.DocumentDB/databaseAccounts/cosmos-opentre" -> null
          - private_ip_address             = "10.1.1.9" -> null
          - subresource_names              = [
              - "Sql",
            ] -> null
        }
    }

  # module.network.azurerm_private_dns_zone.cosmos will be destroyed
  # (because azurerm_private_dns_zone.cosmos is not in configuration)
  - resource "azurerm_private_dns_zone" "cosmos" {
      - id                                                    = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com" -> null
      - max_number_of_record_sets                             = 25000 -> null
      - max_number_of_virtual_network_links                   = 1000 -> null
      - max_number_of_virtual_network_links_with_registration = 100 -> null
      - name                                                  = "privatelink.documents.azure.com" -> null
      - number_of_record_sets                                 = 3 -> null
      - resource_group_name                                   = "rg-opentre" -> null
      - tags                                                  = {} -> null

      - soa_record {
          - email         = "azureprivatedns-host.microsoft.com" -> null
          - expire_time   = 2419200 -> null
          - fqdn          = "privatelink.documents.azure.com." -> null
          - host_name     = "azureprivatedns.net" -> null
          - minimum_ttl   = 10 -> null
          - refresh_time  = 3600 -> null
          - retry_time    = 300 -> null
          - serial_number = 1 -> null
          - tags          = {} -> null
          - ttl           = 3600 -> null
        }
    }

  # module.network.azurerm_private_dns_zone_virtual_network_link.cosmoslink will be destroyed
  # (because azurerm_private_dns_zone_virtual_network_link.cosmoslink is not in configuration)
  - resource "azurerm_private_dns_zone_virtual_network_link" "cosmoslink" {
      - id                    = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com/virtualNetworkLinks/cosmoslink" -> null
      - name                  = "cosmoslink" -> null
      - private_dns_zone_name = "privatelink.documents.azure.com" -> null
      - registration_enabled  = false -> null
      - resolution_policy     = "Default" -> null
      - resource_group_name   = "rg-opentre" -> null
      - tags                  = {} -> null
      - virtual_network_id    = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre/providers/Microsoft.Network/virtualNetworks/vnet-opentre" -> null
    }

Plan: 0 to add, 1 to change, 8 to destroy.
