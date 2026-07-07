# TODO

## Rewrite:
  - [X] Linting (some tweaks required)
  - [X] Configuration
  - [X] Management/deploy 
    - [X] Potential rename outstanding
  - [X] Image builds
    - [ ] Allow individual image to be built seperately
    - [ ] Allow selection of images in GHA
  - [X] Core deploy
  - [X] UI build
  - [X] Letsencrypt
  - [ ] Resource processor rewrite for Porter removal
    - [ ] Credential masking — Porter redacted credential-set values from logs/explain output; the Docker rewrite has no equivalent for secrets in the values pool (`arm_client_secret`, `application_admin_client_secret`, etc.) in `template_runner.py`
  - [ ] Templates
    - [ ] base template
    - [ ] interface definition
    - [X] template registration

## v1.1:
  - [ ] Cosmos replacement
  - [ ] Airlock rewrite for Service Bus -> Queues change
  - [ ] Azure tags?

## Smaller things:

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
  - [NO] move resource names into locals.tf
  - [NO] Create deploy-mgmt and core resource groups in config, and apply roles to these
  - [NO] Move keyvault to mgmt resource group?
  - [X] check whether the resource processor is normally reimaged if cloudconfig changes


  - [ ] Fix this:  "log-${var.opentreid}-francecentral"
  - [ ] Check whether dependency tool picks up packages in cloudinit config
  - UI
    - [ ] Sort out UI unit tests
    - [ ] Upgrade UI packages
    - [ ] Reskin UI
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

  - [ ] Add something that checks available resource names during make apply-config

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

## Passing TF Vars into OpenTofu

- [ ] **Decide and implement how manifest vars are passed to tofu**
  - Current approach: explicit `TOFU_VARS` array with `-var=` flags in `deploy/deploy.sh` — works but will become unwieldy at `core/` scale
  - Preferred approach: add a `tf_vars` section to `config.sample.yaml` (checked in, available in CI) listing which keys should become `TF_VAR_` exports
  - `config_tool.py` reads `tf_vars` from `config.sample.yaml` and appends `TF_VAR_<key>=<value>` lines to `manifest.generated.env` after it is written (works both locally and in CI)
  - CI workflow needs one extra step: call `config_tool.py` to enrich the manifest after the secrets-writing step
  - `load_manifest` in `common/manifest.sh` then just sources the file — no loop, no shell magic
  - Remove `TOFU_VARS` array and all `-var=` flags from `deploy/deploy.sh`


## Global Resource Naming

- [ ] **Investigate globally-unique naming requirements and define a conflict-avoidance strategy**
  - Some Azure resource types require globally unique names (e.g. Key Vault, Storage Account, Container Registry, Service Bus) — name collisions across tenants cause deployment failures
  - Identify which resource types in this project are affected
  - Define a strategy for dynamic name generation that avoids conflicts, options to evaluate:
    - **Subscription ID hash suffix** — derive a short deterministic suffix from the subscription ID so names are unique per subscription without requiring user input
    - **User-supplied suffix** — expose a `uniqueSuffix` deploy parameter and document the requirement
    - **`uniqueString()` in Bicep** — use `uniqueString(subscription().subscriptionId, openTreId)` to generate a stable, collision-resistant suffix automatically


## Centralise Derived Resource Names

- [X] **Avoid duplicating naming conventions across bash and tofu**
  - `RG_NAME`, `SA_NAME`, `CONTAINER_NAME` are currently computed in both `deploy/deploy.sh` and `deploy/tofu/locals.tf`
  - `core/deploy.sh` will also need to reference these (e.g. for backend config pointing at the deploy storage account)
  - Proposed fix: compute names in bash (`common/names.sh`), pass them into tofu as vars, remove `locals.tf` recomputation
  - `common/names.sh` would centralise naming conventions for all stages: `deploy_rg_name()`, `deploy_sa_name()`, `core_rg_name()`, etc.

## Deployment Stacks

- [X] **Switch from `az deployment sub create` to Azure Deployment Stacks**
  - Currently using regular Bicep deployments which orphan resources when removed from the template
  - Deployment stacks track ownership of every resource — removing a resource from the template and redeploying will delete it from Azure
  - Update `deploy/deploy.sh` to use `az stack sub create --action-on-unmanage deleteAll`
  - Update `deploy/destroy.sh` to use `az stack sub delete --action-on-unmanage deleteAll`
  - Stack name suggestion: `opentre-stack`

## Immutable Resource Property Changes

- [X] **Define a strategy for handling immutable resource properties**
  - Some Azure resource properties (e.g. VM `imageReference`, OS disk name) cannot be updated in place — ARM returns `PropertyChangeNotAllowed` and the deployment fails
  - Currently requires manually deleting the affected resource before redeploying
  - Options to evaluate:
    - **Deployment Stacks with resource replacement** — investigate whether Stacks can be combined with a naming/versioning convention to force recreation
    - **Deployment script pre-delete** — a `Microsoft.Resources/deploymentScripts` resource that conditionally deletes the target resource before it is recreated
    - **Naming convention** — append a revision suffix to resource names so Bicep creates a new resource alongside the old one, relying on Stacks to clean up the orphan

## GitHub Runner Authentication

- [NO LONGER APPLICABLE] **Switch from fine-grained PAT to GitHub App token auth**
  - Currently using a fine-grained PAT stored in Key Vault (`github-pat`) for both KEDA scaler auth and runner registration
  - GitHub Apps are preferable for production: tokens auto-rotate hourly and are not tied to a personal account
  - Blocked by: the standard `ghcr.io/actions/actions-runner` base image does not natively exchange a GitHub App private key for a runner registration token — a thin wrapper entrypoint script is needed
  - When ready: store App private key in Key Vault, pass App ID and Installation ID as deploy params, update KEDA scale rule auth in `modules/container-apps.bicep`

## VNet Peering & Outbound Routing

- [NO LONGER APPLICABLE] **Replace NAT Gateway with UDR when peering deploy VNet with core VNet**
  - The deploy VNet currently uses a NAT Gateway for outbound internet access (temporary bootstrap)
  - When the core VNet (with Azure Firewall) is peered, the runner VM will bypass the firewall unless the NAT Gateway is replaced
  - Steps when peering is established:
    - Remove NAT Gateway association from the runner subnet in `vnet.bicep`
    - Add a route table to the runner subnet with `0.0.0.0/0 → core firewall private IP`
    - Delete the NAT Gateway and its public IP
  - Until then, the runner VM has direct internet access which may not meet the intended security posture
