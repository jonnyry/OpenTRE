# Migrating the API from App Service to Azure Container Apps

Assessment of converting `core/terraform/api-webapp/` (currently an `azurerm_linux_web_app`) to
Azure Container Apps.

## Current setup

- `azurerm_service_plan` + `azurerm_linux_web_app`, VNet-integrated via `WebAppSubnet`
  (delegated to `Microsoft.Web/serverFarms`)
- Private endpoint on the web app (`subresource_names = ["sites"]`) into a
  `privatelink.azurewebsites.net` zone
- Two AAD secrets passed via App Service's Key Vault reference syntax in `app_settings`
  (`@Microsoft.KeyVault(SecretUri=...)`)
- Diagnostic settings using App Service log categories (`AppServiceHTTPLogs`, etc.)
- App Gateway backend pool points at the web app's FQDN over HTTPS/443 — host-agnostic,
  unaffected by the migration
- User-assigned identity handles ACR pull, Key Vault, Service Bus, Event Grid, Cosmos, and
  storage RBAC — none of this is App Service-specific and carries over untouched

There are no existing Container Apps resources anywhere else in this repo to copy patterns from
— this would be the first one.

## API code: no changes needed

Checked `services/api` (Dockerfile, `main.py`, `services/logging.py`, and a repo-wide grep for
`WEBSITE_`, `KUDU`, `azurewebsites`, etc.) — nothing App Service-specific:

- Plain FastAPI app served by gunicorn/uvicorn binding `0.0.0.0:8000`. `WEBSITES_PORT=8000` is
  read by the App Service platform, not the app — becomes the Container Apps ingress
  `target_port` instead, no code change.
- Telemetry is self-instrumented via the `azure-monitor-opentelemetry` SDK distro
  (`configure_azure_monitor(...)` in `services/logging.py`), not App Service's codeless
  auto-attach extension — already portable.
- The one App-Service-tied setting is `OTEL_EXPERIMENTAL_RESOURCE_DETECTORS=azure_app_service`.
  The installed `opentelemetry-resource-detector-azure` package only registers `azure_app_service`,
  `azure_functions`, and `azure_vm` detectors — no container-apps equivalent exists. This just
  needs to be dropped/changed in Terraform; not an app code change.

## What the conversion requires

1. Replace `azurerm_service_plan` + `azurerm_linux_web_app` with
   `azurerm_container_app_environment` + `azurerm_container_app`.
2. Change the `WebAppSubnet` delegation from `Microsoft.Web/serverFarms` to
   `Microsoft.App/environments` (subnet is already sized generously enough, currently /26).
3. Rework the private networking model. Container Apps doesn't attach a private endpoint per
   app — instead the environment goes into internal-VNet mode
   (`internal_load_balancer_enabled = true`) and gets its own private DNS zone
   (`privatelink.<region>.azurecontainerapps.io`), replacing the private endpoint +
   `azurewebsites` zone entirely. This is a real architectural change, not a find-replace.
   - The internal load balancer itself is automatic: setting
     `internal_load_balancer_enabled = true` on the environment with an
     `infrastructure_subnet_id` is enough — Azure provisions and manages the Standard LB in a
     hidden managed resource group, same model as AKS. No separate `azurerm_lb` resource to
     write. It is still a billed resource (standard LB pricing), so there's a small cost delta
     versus App Service VNet integration, which doesn't add a separate LB charge.
4. Convert the ~30 `app_settings` into container `env` blocks; convert the two Key Vault
   app-setting refs into proper Container Apps `secret` blocks (`key_vault_secret_id` + identity)
   referenced via `secretRef` — different mechanism, not copy-paste.
5. Swap ACR auth from `container_registry_use_managed_identity` to a Container Apps `registry`
   block (same identity, different syntax).
6. Rewrite diagnostic settings to Container Apps' log categories.
7. Decide scaling/replica config (min/max replicas, HTTP scale rule) to replace the fixed App
   Service Plan SKU/worker count.
8. Drop or replace the `azure_app_service` OTEL resource detector env var (see above).

Everything else (identity, RBAC role assignments, ACR pull role, Key Vault access, App Gateway
backend config) is unaffected.

## Verdict

Medium difficulty. No app code changes needed, but not a trivial resource swap either — the
private networking model is genuinely different (environment-level internal LB vs. per-app
private endpoint), and there's no existing Container Apps pattern in this repo to reuse.
Estimate: ~1–2 days for someone familiar with both resource types, most of it in the networking
rework and testing the Key Vault secret wiring end-to-end.
