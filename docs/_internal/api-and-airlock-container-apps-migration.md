# API (and future airlock-processor) → Azure Container Apps

Extends [`api-webapp-to-container-apps-migration.md`](api-webapp-to-container-apps-migration.md),
which assessed the API move in isolation. This doc adds the networking/DNS detail needed to
actually implement it, plus groundwork for moving airlock-processor onto Container Apps as a
follow-up (**not** implemented as part of this change — see [Deferred: airlock-processor](#deferred-airlock-processor)).

Status: API migration — in progress. Airlock-processor — deferred, research only.

## Networking design questions

These were raised and resolved before implementation started.

**Does moving the API onto its own Container Apps subnet lose any NSG-based isolation?**
No. `core/terraform/network/network_security_groups.tf`'s `default_rules` NSG (`nsg-default-rules`,
used by `WebAppSubnet` along with every other core subnet) has zero custom `security_rule` blocks
— it's empty, relying entirely on Azure's implicit defaults. Nothing changes at the NSG layer.

**Does it affect the firewall?**
No changes needed. `WebAppSubnet` is repurposed in place — only its delegation changes, from
`Microsoft.Web/serverFarms` to `Microsoft.App/environments`. Its CIDR and its IP group
(`azurerm_ip_group.webapp` / `ipg-web-app`) are untouched, so the existing `nrc-web-app-subnet`
rule collection in `core/terraform/firewall/rules.tf` (AAD/ARM on 443) keeps working unmodified.

**Can the existing subnet just be reused?**
Yes. Per `core/terraform/network/locals.tf`, `WebAppSubnet` is a `/26`, which already clears
Container Apps' documented `/27` minimum for the infrastructure subnet. Reused in place — no new
address space, no renumbering.

## Private DNS for the internal environment

Unlike `privatelink.azurewebsites.net` (a fixed, shared zone name that already exists and is
linked to the core VNet), an internal-mode Container Apps environment doesn't resolve through a
pre-existing zone. A private DNS zone has to be created and linked as part of standing up the
environment, with a wildcard `*` A record pointing at the environment's `static_ip_address`.

Resolved: the zone must be named after the environment's own **`default_domain`** (confirmed as a
`computed` attribute on `azurerm_container_app_environment` via a full `tofu providers schema
-json` dump of azurerm 4.80.0 — not a fixed `privatelink.<region>.azurecontainerapps.io` pattern,
which was an earlier, unverified guess). This is also what Microsoft's own docs for
bring-your-own-DNS on internal environments describe: create a zone named exactly
`<default_domain>`, link it to the VNet, add the wildcard record pointing at
`static_ip_address`. Still worth confirming the actual string value against a real `tofu apply`
before locking in downstream references (e.g. does it already start with `internal.`?), but the
mechanism itself (env-specific zone, not a shared one) is now confirmed, not guessed.

This DNS zone/link is created inside the new `container-apps-environment` module (not
`network/`), since the zone name depends on a value only known after the environment resource
exists.

## New module: `core/terraform/container-apps-environment/`

Generic (subnet id / log analytics workspace id as inputs), so it's reusable for airlock later:

- `azurerm_container_app_environment.this` — `infrastructure_subnet_id`, `internal_load_balancer_enabled = true`, `log_analytics_workspace_id`.
- Private DNS zone + VNet link + wildcard record (see above).
- Outputs: `container_app_environment_id`, `default_domain`, `static_ip_address`.

Wired into `core/terraform/main.tf` after `module.azure-monitor` and `module.network`, before
`module.api-webapp`.

## API conversion

See the existing assessment's [What the conversion requires](api-webapp-to-container-apps-migration.md#what-the-conversion-requires)
for the full app_settings → env mapping, Key Vault secret block conversion, ACR registry auth,
startup probe replacing `WEBSITES_CONTAINER_START_TIME_LIMIT`, and diagnostic settings changes.
App Gateway needs no resource restructuring — its backend pool is already FQDN-based and
host-agnostic; it just needs the new `api_fqdn` to resolve once the DNS zone above is linked.

### `azurerm_container_app` schema notes (azurerm 4.80.0, verified via provider schema dump)

Concrete shape to implement against, so this doesn't need re-deriving next time:

- `template.container.cpu` and `.memory` are **required**, no default — Consumption plan only
  accepts fixed pairs (0.25/0.5Gi, 0.5/1Gi, 0.75/1.5Gi, 1.0/2Gi, ... up to 2.0/4Gi). Current
  `core_app_service_plan_sku` is `P0v3` (1 vCPU / 4 GiB) — closest Consumption pair is `1.0`
  CPU / `2Gi` memory; the extra headroom P0v3 has isn't available at that CPU tier, so this is a
  real (probably fine, but worth flagging) resource decrease, not a like-for-like match. Starting
  point: `cpu = 1.0`, `memory = "2Gi"`, `min_replicas = 1`, `max_replicas = 3`.
- `secret` blocks (nesting: `set`) take `key_vault_secret_id` + `identity` (a string — the UAI's
  resource ID) directly; app code references them from `env` via `secret_name`, not by value.
- `registry` blocks (nesting: `list`, repeatable) take `server` + `identity` (string, UAI resource
  ID) — same shape as `secret`'s identity field.
- `ingress.target_port` is required; `ingress.transport` and `external_enabled` are optional —
  matches the plan's `target_port = 8000`, `external_enabled = false`.
- `startup_probe` / `readiness_probe` / `liveness_probe` all live under
  `template.container`, each with `initial_delay`, `timeout`, `failure_count_threshold`,
  `interval_seconds`, and a required `transport` (`HTTP`/`TCP`/`gRPC`) + `port`. For the Postgres
  migration wait, `startup_probe { transport = "TCP", port = 8000, initial_delay = 30,
  period... }` sized generously (e.g. failure_count_threshold high enough to cover ~20 min) is
  the mechanical replacement for `WEBSITES_CONTAINER_START_TIME_LIMIT = "1800"`.
- `custom_scale_rule.metadata` is a plain `map(string)` — confirms the KEDA `azure-queue` scaler
  approach noted below for airlock is mechanically usable once picked up (`identity_id` is a
  direct optional argument on the block, not buried in an `auth` sub-block).

## Deferred: airlock-processor

Investigated as a candidate to share this work, but scoped out — revisit later with dedicated
time rather than folding into the API migration.

`azurerm` 4.80.0 has no typed support for official "Functions on Container Apps" hosting
(`azurerm_linux_function_app` only ever points at an App Service Plan). The viable approach is to
run airlock-processor as a plain `azurerm_container_app` using the same Functions-host Docker
image (`mcr.microsoft.com/azure-functions/python:4-python3.12`) it already builds. This does
**not** change airlock's code, triggers, or runtime — the container still runs the genuine Azure
Functions host process, same `function.json` queue-trigger bindings, same Python code. Only the
hosting/scaling ARM resource type changes: Azure stops recognizing it as a "Function App" resource,
and Container Apps' own KEDA-based scaling has to replicate what the Functions platform's built-in
scale controller currently does for free. Microsoft documents running this exact base image via
plain `docker run` for AKS/KEDA scenarios — it ships its own entrypoint, no Dockerfile changes
expected.

Two concrete risks to resolve when this is picked up:

- **`AzureWebJobsStorage__accountName` gap**: today `storage_account_name` /
  `storage_uses_managed_identity` on `azurerm_linux_function_app` silently expand into the full
  `AzureWebJobsStorage__*` app-setting set. A future explicit `env` block only reproduces
  `__clientId`/`__credential` from that expansion — `__accountName` would need to be added
  explicitly, or the Functions host won't know which storage account to poll.
- **KEDA scaling needs identity-based auth**, which the typed `azure_queue_scale_rule` block
  doesn't support (secret-based only), and the airlock storage account has
  `shared_access_key_enabled = false`. Would need `custom_scale_rule` with
  `custom_rule_type = "azure-queue"` and `identity_id = azurerm_user_assigned_identity.airlock_id.id`
  instead (confirmed to exist via provider schema + an upstream PR; exact metadata keys
  unverified). One block per queue — 4 total (`blob_created`, `status_changed`, `scan_result`,
  `data_deletion`; `step_result` is consumed by the API, not airlock). Do not enable shared keys
  to route around this without explicit sign-off — that would be a real security posture
  regression.

Networking: `AirlockProcessorSubnet` would need the same `Microsoft.Web/serverFarms` →
`Microsoft.App/environments` delegation swap `WebAppSubnet` gets here. Whether airlock gets its
own environment or shares the API's can be decided then — no security difference either way (an
environment adds no inter-app network policy of its own; the only real delta is whether the two
apps' IP groups/firewall rule collections stay separate or get consolidated), so it's purely a
convenience/infra-footprint call to make with fresh eyes at the time.
