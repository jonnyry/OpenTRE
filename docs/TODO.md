# TODO

## Rewrite:
  - [ ] Resource processor rewrite for Porter removal
    - [ ] Credential masking — Porter redacted credential-set values from logs/explain output; the Docker rewrite has no equivalent for secrets in the values pool (`arm_client_secret`, `application_admin_client_secret`, etc.) in `template_runner.py`
  - [ ] Templates
    - [ ] base template
    - [ ] interface definition

## v1.1:
  - [ ] Cosmos replacement
  - [ ] Airlock rewrite for Service Bus -> Queues change
  - [ ] Azure tags?

## Smaller things:

  - [ ] Fix this:  "log-${var.opentreid}-francecentral"
  - [ ] Check whether dependency tool picks up packages in cloudinit config
  - [ ] Change shell script variable names to lowercase where not env vars

  - [ ] Change the core vnet to declare seperate azurerm_subnet resources to fix this error:

      {"error":{"code":"SubnetsNotProvisioned","message":"Cannot proceed with operation because subnets airlockeventssubnet, airlocknotificationsubnet of the virtual network /subscriptions/***/resourceGroups/***/providers/Microsoft.Network/virtualNetworks/vnet-*** are not provisioned. They are in Updating state.","details":[]}}]

      When Azure accepts the VNet PUT, it returns success once the request is accepted, but subnets — especially ones with delegations and service endpoints, like AirlockEventsSubnet and AirlockNotificationSubnet — can still be provisioning asynchronously in the background ("Updating" state) for a few seconds after that. The azurerm_virtual_network resource only polls the VNet's own provisioning state, not each subnet's, so Terraform marks it "complete" too early.

  - Config
    - [ ] Add something that checks available resource names during make apply-config

  - UI
    - [ ] Sort out UI unit tests
    - [ ] Upgrade UI packages
    - [ ] Reskin UI
    - [ ] Show template version in UI when adding/updating
  - Build
    - [ ] Do we need something to restart the API and RP on deploy?
    - [ ] Add user permissions check for make config - and possibly other build steps?
    - [ ] Shift tre_url to config, currently calculated in common/libraries/opentre.sh
  - Terraform
    - [ ] See whether zones can be taken out of ignore lifecycle
    - [ ] Auto injection of tfvars?
    - [ ] Convert RP VM to use SSH key
  - Linters
    - [ ] Security linter Checkov
    - [ ] Security linter Bandit
    - [ ] Consider unification of linting install and run. GitHub actions and local linting are managed separately
    - [ ] Config for Ruff to add more rules
  - Workspace
    - [ ] Add private endpoints to backup vault

  - [ ] look into these three:

        enable_airlock_email_check                      = false
        logging_level                                   = "WARNING"
        user_management_enabled                         = false
        rp_bundle_values                                 = {}
        enable_airlock_malware_scanning                  = var.enable_airlock_malware_scanning
        auto_grant_workspace_consent                     = true
        
  - [ ] sort out api client id & secret
    - [ ] either go to managed identity (passwordless)
    - [ ] or use ephemeral resources to keep the credentials out of state
  - [ ] flatten common out into libraries and tools/scripts (as in move them up to the root)
  - [ ] Turn on Defender for Cloud
  - [ ] Consider switching log:: commands to stderr So that on GitHub actions stdout and stderr ordering doesn't mix up
  - [ ] Decide and implement how manifest vars are passed to tofu
  - [ ] Create deploy-mgmt and core resource groups in config, and apply roles to these
  - [ ] Investigate globally-unique naming requirements and define a conflict-avoidance strategy
  - [ ] Create derived names in common/names.sh


  - [ ] Check out workspace tf drift:

 # module.airlock.azurerm_storage_account_network_rules.sa_export_inprogress_rules will be updated in-place
  ~ resource "azurerm_storage_account_network_rules" "sa_export_inprogress_rules" {
        id                         = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre-ws-fcc6/providers/Microsoft.Storage/storageAccounts/saairlexpinprogwsfcc6"
        # (5 unchanged attributes hidden)

      - private_link_access {
          - endpoint_resource_id = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/providers/Microsoft.Security/datascanners/StorageDataScanner" -> null
          - endpoint_tenant_id   = "b01d19bc-c433-4979-8c22-0ab67698e484" -> null
        }
    }

  # module.storage.azurerm_storage_account.stg will be updated in-place
  ~ resource "azurerm_storage_account" "stg" {
        id                                = "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre-ws-fcc6/providers/Microsoft.Storage/storageAccounts/sawsfcc6"
        name                              = "sawsfcc6"
        tags                              = {}
        # (41 unchanged attributes hidden)

      ~ share_properties {
          ~ retention_policy {
              ~ days = 14 -> 7
            }
        }

        # (2 unchanged blocks hidden)
    }  

## Done:

Large:
  - [X] Linting (some tweaks required)
  - [X] Configuration
  - [X] Management/deploy 
    - [X] Potential rename outstanding
  - [X] Image builds
    - [X] Allow individual image to be built seperately
    - [X] Allow selection of images in GHA
  - [X] Core deploy
  - [X] UI build
  - [X] Letsencrypt
  - [X] Template registration


Smaller:
  - [X] Write delete TRE script
  - [X] Rename terraform directories back to tofu
  - [X] Add terraform validate
  - [X] Fix stupid names of azure_sp vars in config
  - [X] Put web storage account name into config.yaml so it can be read by ui build
  - [X] Add mgmt_resource_names and core_resource_names to config.yaml
  - [X] Look at identities
    - [X] ui_client_id
    - [X] api_client_id
    - [X] application_admin - what's this?
  - [X] Rename /deploy /mgmt
  - [X] rename resource_group_name to core_resource_group_name to make it clearer (in TF)
  - [X] check whether the resource processor is normally reimaged if cloudconfig changes

Old/Not done:
  - [NO] move resource names into locals.tf
  - [NO] Move keyvault to mgmt resource group?
  - [OLD] Switch from `az deployment sub create` to Azure Deployment Stacks
  - [OLD] Define a strategy for handling immutable resource properties
  - [OLD] Switch from fine-grained PAT to GitHub App token auth
  - [OLD] Replace NAT Gateway with UDR when peering deploy VNet with core VNet

