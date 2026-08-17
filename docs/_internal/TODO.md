# TODO

## v0.5.1

  - [X] Python - configure pyright excludes
  - [X] Create merge tracker document and tool
  - [X] Docs - add merge tracker
  - [X] Docs - add dependency tracker
  - [X] Make - Add final summary step to make all
  - [X] Templates - Migrate mysql and azuresql templates 
  - [X] initial user, add as TRE user
  - [X] the github options don't make sense for someone just wanting to deploy directly from my repo
  - [X] Add RJSF widget for assign VM to user
  - [ ] Migrate airlock review VMs
  - [ ] Changing TRE role should not require log out and log back in
  - [ ] Docs - simplify quick start
  - [ ] Bash - use lowercase variable naming convention 
  - [ ] Make - Add progress with tmux for make all
  - [ ] Upstream - Merge across latest upstream changes
  - [ ] Migrate VMs off Standard B2
  - [ ] DNS policy job to fetch CNAMEs
  - [ ] Add some views/ extra columns to the database
  - [ ] Docs - If change service principal secrets - say to run deploy-core
  - [ ] image gallery id for custom VMs
  - [ ] improve error handling in API when deployment status update fails
  - [ ] RP - don't allow interleaving of template pipeline installs
  - [ ] Custom VM builds
  - [ ] Test terraform parallelism
  - [ ] Airlock processor - disable public network access
  
## v0.6.0 preview release
- [ ] create a make check-permissions and call at the start of make all
- [ ] implement a workspace archive/unarchive or dehydrate/rehydrate

## Plan

- [ ] implement make plan-core
- [ ] implement plan for templates

## v1.1:
  - [ ] Azure tags?
  - [ ] Template features:
    - [ ] Add/edit resource to be able to load dynamic data - e.g. users, VMs/workspaces for airlock review etc
    - [ ] Template requires - e.g. Linux VM requires the Package mirror to be deployed, package mirror requires the certs service to be deployed
    - [ ] Max instances of template deployments (e.g. 1 guac instance per workspace, 1 package mirror instance per TRE) 
    - [ ] Be able to request workspace resource names - e.g. workspace_vnet_name, workspace_resource_group_name etc
  - [ ] Create an internally accessible TRE portal / docs site
  - [ ] Management screens within the TRE:
    - [ ] View firewall / DNS allows plus blocks
    - [ ] View RP runs
    - [ ] View logins
    - [ ] Audit from workspaces
    - [ ] Costs

## Smaller things:

  - Entra
    - [ ] Rename Enterprise apps - include opentre and the opentreid in name to make easier to find
    - [ ] Logic app to sync group membership with Enterprise App membership?
    - [ ] Group name customisation

  - Docs
    - [ ] Consider adding additional aim around production ready/grade/quality

  - UI
    - [ ] Switch to Inter font
    - [ ] Change app icon - to CubeShape? but then what for workspace?
    - [ ] Get rid of sharepoint link
    - [ ] Fix issue regarding chunk size on UI build
    - [ ] Sort out UI unit tests
    - [ ] Upgrade UI packages
    - [ ] Reskin UI
    - [ ] Show template version in UI when adding/updating
    - [ ] Add workspace short ID to workspace card
    - [ ] Why are there two index.html files

  - DNS
    - [ ] Have something polling "core" DNS names and updating CNAMES underneath where they fail

  - Naming
    - [ ] Fix id-vmss-name / rp-identity-name naming confusion
    - [ ] Rename VMSS_MSI_ID to VMSS_MSI_CLIENT_ID or VMSS_CLIENT_ID
    - [ ] opentreid vs treid?
    - [ ] Fix this:  "log-${var.opentreid}-francecentral"

  - Guacamole VMs
    - [ ] Test reset password on windows / linux VM
    - [ ] Something to re-run cloud init where a machine init failed?

  - Bash
    - [ ] Switch bash scripts to say "make deploy-core" rather than "deploy-core.sh"?
    - [ ] Change shell script variable names to lowercase where not env vars
    - [ ] consistently use manifest::require_vars across shell scripts
  
  - Templates
    - [ ] Log library helper for inside bundles, also printing az/tofu commands

  - DB
    - [ ] Ensure the permissions / user creation runs every time in case the principal IDs change
    - [ ] Add stored procedures
    - [ ] Add tests/invocation of stored functions as part of test/linting suite

  - Config
    - [ ] Add something that checks available resource names during make setup

  - Build
    - [ ] Shift tre_url to config, currently calculated in common/libraries/opentre.sh

  - Terraform
    - [ ] Use versionless secret identifiers 
    - [ ] See whether zones can be taken out of ignore lifecycle
    - [ ] Auto injection of tfvars?
    - [ ] Convert RP VM to use SSH key
    - [ ] look into these three:

        enable_airlock_email_check                      = false
        logging_level                                   = "WARNING"
        rp_bundle_values                                 = {}

  - Linters
    - [ ] Security linter Checkov
    - [ ] Security linter Bandit
    - [ ] Consider unification of linting install and run. GitHub actions and local linting are managed separately
    - [ ] Config for Ruff to add more rules

  - Workspace
    - [ ] Add private endpoints to backup vault

  - CLI
    - [ ] Look into why you can't log on as a local user

  - Other

  - [ ] Azure Update Manager support
  - [ ] Embed a product version into the repo + UI
  - [ ] Check whether dependency tool picks up packages in cloudinit config
  - [ ] sort out api client id & secret
    - [ ] either go to managed identity (passwordless)
    - [ ] or use ephemeral resources to keep the credentials out of state
  - [ ] flatten common out into libraries and tools/scripts (as in move them up to the root)
  - [ ] Turn on Defender for Cloud
  - [ ] Consider switching log:: commands to stderr So that on GitHub actions stdout and stderr ordering doesn't mix up
  - [ ] Create deploy-mgmt and core resource groups in config, and apply roles to these
  - [ ] Investigate globally-unique naming requirements and define a conflict-avoidance strategy  

## Maybes:

  - [ ] Move vars that be derived from tofu output there
  - [ ] Rename opentre.sh to names.sh

## Sporadic TF errors:

  - [ ] Tricky one, as a plain retry will then cause an error, because the resource already exists and not in the state

      │ Error: Provider produced inconsistent result after apply
      │
      │ When applying changes to
      │ module.resource-processor.azurerm_user_assigned_identity.vmss_msi, provider
      │ "provider[\"registry.opentofu.org/hashicorp/azurerm\"]" produced an
      │ unexpected new value: root object was present, but now absent.
      │
      │ This is a bug in the provider, which should be reported in the provider's
      │ own issue tracker.
      ╵  

  - [ ] When deleting a workspace template with backup enabled:

      Error: Failed to delete resource deleting Resource: (ResourceId "/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre-ws-0d06/providers/Microsoft.Storage/storageAccounts/saws0d06/fileServices/default/shares/vm-shared-storage" / Api Version "2023-05-01"): DELETE https://management.azure.com/subscriptions/f2dc984e-2c1e-46b3-a4e4-8fec14928106/resourceGroups/rg-opentre-ws-0d06/providers/Microsoft.Storage/storageAccounts/saws0d06/fileServices/default/shares/vm-shared-storage -------------------------------------------------------------------------------- RESPONSE 409: 409 Conflict ERROR CODE: DeleteShareWhenSnapshotLeased -------------------------------------------------------------------------------- { "error": { "code": "DeleteShareWhenSnapshotLeased", "message": "Unable to delete share because one or more share snapshots have active leases. Release the share snapshot leases or delete the share with the include-leased parameter for x-ms-delete-snapshots.\nRequestId:d5419eab-501a-0040-36c2-11ca57000000\nTime:2026-07-12T05:52:54.9918522Z" } }  

## Done:

Large:
  - [X] Linting (some tweaks required)
  - [X] Configuration
  - [X] Management/deploy 
    - [X] Potential rename outstanding
  - [X] Image builds
    - [X] Allow individual image to be built separately
    - [X] Allow selection of images in GHA
  - [X] Core deploy
  - [X] UI build
  - [X] Letsencrypt
  - [X] Template registration
  - [X] Cosmos replacement
  - [X] Airlock Service Bus -> Queues change
  - [X] Resource processor rewrite for Porter removal
    - [X] Credential masking — Porter redacted credential-set values from logs/explain output; the Docker rewrite has no equivalent for secrets in the values pool (`arm_client_secret`, `application_admin_client_secret`, etc.) in `template_runner.py`
  - [X] Templates
    - [X] base template
    - [X] interface definition
    - [X] migrate azuretre templates

Smaller:
  - [X] Remove current Microsoft favicon.ico
  - [X] Implement Hugo static site renderer
  - [X] Implement link checker
  - [X] fix initial provider registrations + encryption at host feature
  - [X] end to end make all local deployment
  - [X] check whether its possible to create an environment in a github free account (yes it is)
  - [X] deploying user permissions, and grant permissions during make setup
  - [X] change config to make GitHub settings optional
  - [X] getting started docs page
  - [X] clean current repo commit messages
  - [X] tag a v0.5.0 release
  - [X] Add user permissions check for make setup - and possibly other build steps?
  - [X] Change `make config` to `make setup`?
  - [X] Setup github pages
  - [X] Output encoding — `_parse_output_value` in `template_runner.py` guesses whether a jsonencode()'d list/dict output needs decoding by sniffing for `{`/`[` in the string, ported as-is from Porter's old behaviour. Replace with an explicit per-output attribute on the template (e.g. `encoding: base64`) instead of guessing from content
  - [X] Codespell
  - [X] Create derived names in common/opentre.sh
  - [X] Add API python test suite to linters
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
  - [X] Fix workspace tf drift (storage data scanner, storage account soft delete retention min days)
  - [X] Setting to disable cost retrieval
  - [X] add config values
        enable_airlock_malware_scanning                  = var.enable_airlock_malware_scanning
        user_management_enabled                         = false
        auto_grant_workspace_consent                     = true
  - [X] Do we need something to restart the API and RP on deploy? (RP is restarted when cloud config changes)
  - [X] Decide and implement how manifest vars are passed to tofu (keep current explicit strategy)

  - [X] Change the core vnet to declare separate azurerm_subnet resources to fix this error:

      {"error":{"code":"SubnetsNotProvisioned","message":"Cannot proceed with operation because subnets airlockeventssubnet, airlocknotificationsubnet of the virtual network /subscriptions/***/resourceGroups/***/providers/Microsoft.Network/virtualNetworks/vnet-*** are not provisioned. They are in Updating state.","details":[]}}]

Old/Not done:
  - [NO] Change `make all` to `make deploy-all`?
  - [NO] move resource names into locals.tf
  - [NO] Move keyvault to mgmt resource group?
  - [OLD] Switch from `az deployment sub create` to Azure Deployment Stacks
  - [OLD] Define a strategy for handling immutable resource properties
  - [OLD] Switch from fine-grained PAT to GitHub App token auth
  - [OLD] Replace NAT Gateway with UDR when peering deploy VNet with core VNet
  - [NO] Look at pkgdown https://pkgdown.r-lib.org/articles/pkgdown.html / https://aptemus.github.io/bodsr2/
  - [NO] Look at VitePress

