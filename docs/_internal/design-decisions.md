# Design decisions

Change:
- Terraform -> OpenTofu
- Porter -> Custom
- Cosmos App DB -> SQL
- Cosmos Mongo -> Scrap
- Azure Service Bus -> SQL
- VMSS -> VM
- Airlock -> Reduce storage accounts



## IAC

### Terraform

**Positives**

- Requires state file persisted in network available storage account
- 
- 

### Bicep

**Positives**

- No state file, therefore no storage container required, or bootstrapping
- Doesn't require data plane to:
  - create containers in storage account
  - write secrets to keyvault
- Microsoft first class product

**Negatives**

- What-If (terraform plan equivalent) is poor and noisy
- Cannot handle immutable property updates - e.g. VM OS image - fails rather than resource replacement
    - therefore requires manual handling
- Doesn't delete resources when they are removed from bicep file (as no state tracking)
    - therefore requires manual handling
    - Stacks improves this although feature incomplete currently (no What-If)

### OpenTofu

## Bicep for initial bootstrapping

Use Bicep to set up the initial GitHub private runner for simplicity:

- no state file and therefore no storage account to hold it
- can write the SSH private key to the keyvault over the control plane

# Terraform

## GitHub private runners

