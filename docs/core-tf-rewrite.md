The proposed v2 module structure:


core/terraform/
├── main.tf              ← only module blocks + resource_group + 1 route (see below)
├── variables.tf
├── outputs.tf
├── locals.tf
├── data.tf
│
└── modules/
    ├── network/         ← VNet, subnets, NSGs, DNS zones (all of them), route tables, IP groups
    ├── routing/         ← just azurerm_route.default_route (see below)
    ├── observability/   ← Log Analytics, App Insights (current azure-monitor/)
    ├── firewall/        ← keep as-is
    ├── keyvault/        ← Key Vault, CMK key, encryption identity, role assignments, secrets
    ├── identity/        ← API managed identity + its role assignments
    ├── messaging/       ← Service Bus, queues, private endpoint, DNS zone
    ├── state-store/     ← CosmosDB (TRE state) + private endpoint
    ├── storage/         ← Storage account + private endpoints
    ├── api/             ← App Service Plan, Web App, private endpoint, diagnostics
    ├── gateway/         ← current appgateway/
    ├── airlock/         ← keep as-is
    ├── resource-processor/ ← current resource_processor/vmss_porter/
    ├── bastion/         ← Bastion host + public IP
    └── dns-policy/      ← DNS security policy
The dependency DAG this creates:


network
  ├── observability
  ├── firewall ──→ routing (solves the circular dep)
  ├── keyvault
  ├── identity
  ├── messaging
  ├── state-store
  ├── storage
  └── bastion

observability + keyvault + identity + messaging + state-store + storage
  └── api
      └── gateway
      └── airlock
          └── resource-processor
Key decisions:

module.routing for the default route. Currently routetable.tf has azurerm_route.default_route in root because it needs both module.network.route_table_name and module.firewall.private_ip_address at the same time — you can't put it in either without a cycle. A tiny module.routing that takes both as inputs makes this explicit rather than leaving a stray resource in root with a comment explaining why it's there.

module.keyvault absorbs CMK encryption. keyvault.tf and cmk_encryption.tf are currently separate in root but tightly coupled — the CMK key lives in the vault, the encryption identity needs vault access. Merging them into one module gives it a clean interface: inputs are tre_id, network, identity; outputs are vault_uri, vault_id, encryption_key_versionless_id.

All DNS zones move into module.network. Right now zones are split across the network module, dns_zones_non_core.tf, and an orphaned nexus zone. The network module should own all private DNS zones — including the non-core ones pre-created for workspaces. The VNet links for non-core zones become a single for_each inside the module instead of four individually-named resources in root.

module.identity splits from the API. Currently api-identity.tf is separate but in root. The identity and its role assignments (vm_contributor, acrpull, servicebus_sender, servicebus_receiver, cosmos_contributor) should be their own module — other modules (resource-processor, api) both depend on this identity, so it shouldn't live inside the API module.

What root main.tf becomes: Just module instantiations, wiring outputs to inputs, and the resource group. No business logic, no resources except azurerm_resource_group.core. Anyone reading it gets the full architecture in 150 lines without needing to open a single module.

What this buys you over the current state:

modules_move_definitions.tf doesn't exist — no migration history to carry forward
The circular dependency is named and contained, not leaked into root
DNS zone management is one place, one pattern
Root is readable as an architecture diagram
Modules match how the team talks about the system ("the keyvault stuff", "the messaging stuff")


Rewrite ordering:

Layer 0 — Foundation
network — everything depends on it; nothing else is testable without it. Also absorb dns_zones_non_core.tf here since you're touching it anyway.

Layer 1 — Platform primitives (depend only on network)
2. observability — nearly every subsequent module sends diagnostics to Log Analytics. Get it in early so the modules you build next can wire up diagnostics properly from the start rather than adding them later.
3. identity — the API managed identity and its role assignments. It has almost no dependencies itself but is referenced by keyvault, api, and resource-processor. Unblock those now.

Layer 2 — Infrastructure services (depend on network + observability)
4. firewall + routing together — firewall needs network; routing needs firewall. They're one logical step. This is also where you implement the module.routing fix for the circular dependency.
5. keyvault — needs network (shared subnet for PE), identity (role assignment to API identity), observability (diagnostics). Simple without CMK.
6. messaging — service bus, queues, private endpoint. Airlock and API both need it; get it done before them.
7. storage and state-store — both depend on network + observability only, can be done in either order or in parallel if you have bandwidth.

Layer 3 — Application services (depend on layer 2)
8. airlock — depends on network, messaging, storage, observability. No dependency on API or keyvault, so it can go before those.
9. gateway — depends on network, keyvault, observability. Independent of airlock and API.

Layer 4 — Capstone
10. api — depends on almost everything above: network, identity, keyvault, messaging, state-store, observability, airlock outputs. Build it last among the application tier.
11. resource-processor — depends on api, keyvault, messaging, network. True last step.

Slot anywhere after network:

bastion — no dependencies beyond network + resource group
dns-policy — depends on network DNS zones
The practical rule: if a module only outputs things and doesn't consume other module outputs, it goes early. If it consumes many module outputs (api, resource-processor), it goes last. Observability is the one to prioritise even though it's not foundational — you'll regret building 10 modules and then having to retrofit diagnostics into all of them.