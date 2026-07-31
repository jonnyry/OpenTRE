# AzureTRE — Airlock: Service Bus → Storage Queues

> Written 2026-07-19.
>
> **Scope:** Replace the five Airlock Service Bus resources — `step_result`, `status_changed`,
> `scan_result`, `data_deletion` queues, and the `blob_created` topic/subscription — with Azure
> Storage Queues on the Airlock Function App's own storage account
> (`sa_airlock_processor_func_app`). The Service Bus namespace itself is **not** removed here —
> the `airlock_notification` topic (an unrelated, out-of-scope external-notification mechanism)
> still targets it, and so does `templates/workspaces/base`'s own SB namespace lookup for
> anything not covered below.

**Supersedes:** Part 2 (Airlock → Storage Queues) of
[`AZURETRE_SB_REPLACEMENT.md`](AZURETRE_SB_REPLACEMENT.md), which sketched this migration but
was never implemented. Part 1 of that doc (provisioning queues → Postgres) was itself superseded
earlier by [`docs/database/AZURETRE_QUEUE_MIGRATION.md`](../database/AZURETRE_QUEUE_MIGRATION.md).
With this doc, both halves of the original Service Bus removal plan are now built.

**Two corrections to the original sketch, found during implementation:**

1. **Missing base64 decode.** EventGrid's Storage Queue destination always base64-encodes the
   event payload before writing it to the queue. The original doc's Function trigger sketch
   (`msg.get_body().decode()`) would have handed `json.loads` a base64 string and thrown on every
   message. Every trigger now does `base64.b64decode(msg.get_body()).decode('utf-8')` instead —
   see `services/airlock-processor/*/__init__.py`.
2. **No new connection settings needed.** All five queues live in the Function App's *own* host
   storage account (`sa_airlock_processor_func_app`), which the app already talks to via
   `AzureWebJobsStorage` (with `storage_uses_managed_identity = true`). Every `queueTrigger`
   binding just uses `"connection": "AzureWebJobsStorage"` — no new app settings, no separate
   storage-queue connection block, unlike the original sketch's `AIRLOCK_STORAGE_QUEUE_CONNECTION`
   proposal.

---

## RBAC model

Every producer/consumer of these queues gets exactly the role its side of the exchange needs,
scoped to the one storage account — no broader storage or Service Bus grants left behind:

| Identity | Role | Scope | Why |
|---|---|---|---|
| 7 EventGrid topic/system-topic identities (`step_result`, `status_changed`, `scan_result`, `data_deletion`, `import_inprogress`, `import_rejected`, `import_blocked`, `export_approved`) | `Storage Queue Data Message Sender` | `sa_airlock_processor_func_app` | Writes events into the matching queue |
| 4 workspace-level EventGrid system-topic identities (`import_approved`, `export_inprogress`, `export_rejected`, `export_blocked`) | `Storage Queue Data Message Sender` | same storage account, looked up via `data "azurerm_storage_account"` in the workspace template | Same as above, for the `blob_created` queue specifically |
| Airlock Function App identity (`airlock_id`) | `Storage Queue Data Contributor` | `sa_airlock_processor_func_app` | Already existed pre-migration (used by the function host's own runtime storage needs) — turned out to already cover full read/write on the queues, so no new role was needed here at all |
| API identity (`api_id`) | `Storage Queue Data Message Processor` | `sa_airlock_processor_func_app` | Reads and deletes `step_result` messages |

The Airlock Function identity's two Service Bus roles (`Azure Service Bus Data Sender`/`Receiver`)
and the API identity's two (`Azure Service Bus Data Sender`/`Receiver`, previously shared with the
now-Postgres provisioning queues) were removed — nothing on either identity talks to Service Bus
for airlock purposes anymore. `airlock_notification`'s own SB sender role is untouched (out of
scope, see above).

---

## Terraform changes

| File | Change |
|---|---|
| `core/terraform/airlock/service_bus.tf` | Deleted |
| `core/terraform/airlock/storage_queues.tf` | **New** — 5 `azurerm_storage_queue` resources on `sa_airlock_processor_func_app`, reusing the existing queue-name locals |
| `core/terraform/airlock/eventgrid_subscriptions.tf` | All 8 subscriptions (4 direct queues + 4 `blob_created` sources) swapped from `service_bus_queue_endpoint`/`service_bus_topic_endpoint` to `storage_queue_endpoint { storage_account_id, queue_name }` |
| `core/terraform/airlock/eventgrid_topic_roles.tf` | 7 role assignments swapped `Azure Service Bus Data Sender` → `Storage Queue Data Message Sender`; `airlock_notification`'s SB role left as-is |
| `core/terraform/airlock/identity.tf` | Removed the Airlock Function identity's 2 SB roles (subsumed by its existing `Storage Queue Data Contributor`) |
| `core/terraform/airlock/airlock_processor.tf` | Removed all `SERVICEBUS_CONNECTION*` app settings and `BLOB_CREATED_TOPIC_NAME`/`TOPIC_SUBSCRIPTION_NAME`; added `AIRLOCK_BLOB_CREATED_QUEUE_NAME` |
| `core/terraform/airlock/outputs.tf` | `service_bus_step_result_queue_name` → `airlock_processor_storage_account_name`, `airlock_processor_storage_account_id`, `airlock_step_result_queue_name` |
| `core/terraform/airlock/variables.tf`, `locals.tf` | Dropped `servicebus_fqdn` (unused after this) and the SB-only locals (`servicebus_connection`, `blob_created_al_processor_subscription_name`) |
| `core/terraform/api-webapp/identity.tf` | Removed the API identity's 2 SB roles; added `Storage Queue Data Message Processor` on the airlock storage account |
| `core/terraform/api-webapp/api-webapp.tf` | `SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE`/`SERVICE_BUS_STEP_RESULT_QUEUE` → `AIRLOCK_STORAGE_ACCOUNT_NAME`/`AIRLOCK_STEP_RESULT_QUEUE_NAME` |
| `core/terraform/api-webapp/variables.tf` | Same rename, plus dropped `servicebus_namespace_id`/`service_bus_namespace_fqdn` (nothing on this identity needs them anymore) |
| `core/terraform/main.tf` | Rewired the `airlock` → `api-webapp` module outputs to match |
| `templates/workspaces/base/terraform/airlock/data.tf` | `data "azurerm_servicebus_namespace"` + `data "azurerm_servicebus_topic"` → single `data "azurerm_storage_account" "airlock_processor_func_app"`, looked up by the same `stairlockp<tre_id>` naming convention the core module uses |
| `templates/workspaces/base/terraform/airlock/eventgrid_topics.tf` | The 4 workspace-level `blob_created` subscriptions + role assignments swapped the same way as the core module's |
| `templates/workspaces/base/terraform/{locals,main}.tf` | `sb_name` → `airlock_processor_storage_account_name` |
| `templates/workspaces/base/template.yaml` | Version bumped `1.0.0` → `1.0.1` — **existing deployed workspaces need a `terraform apply`/template upgrade to pick this up**, since the workspace-level `blob_created` routing lives in their own Terraform state, not the core deployment's |

## Airlock Function App changes

All four triggers (`BlobCreatedTrigger`, `StatusChangedQueueTrigger`, `ScanResultTrigger`,
`DataDeletionTrigger`) changed identically:

- `function.json`: `"type": "serviceBusTrigger"` (+ `topicName`/`subscriptionName` or `queueName`,
  `connection`, `accessRights`, `autoComplete`) → `"type": "queueTrigger"` with just `queueName`
  and `"connection": "AzureWebJobsStorage"`.
- `__init__.py`: `msg: func.ServiceBusMessage` → `msg: func.QueueMessage`; body decode changed
  from `msg.get_body().decode('utf-8')` to `base64.b64decode(msg.get_body()).decode('utf-8')`
  (see correction #1 above).

`_version.py` bumped `0.8.9` → `0.9.0`. `services/airlock-processor/requirements.txt` never had
an `azure-servicebus` dependency (the triggers only ever used the `azure.functions` binding
types), so no dependency changes were needed there.

## API changes

- **`service_bus/airlock_request_status_update.py`** — `receive_messages()` rewritten from the
  Service Bus SDK (`ServiceBusClient`, session-based `receive_messages`/`complete_message`/
  `abandon_message`) to `azure.storage.queue.aio.QueueClient`
  (`receive_messages(max_messages=10, visibility_timeout=60)` / `delete_message`). A failed
  message is simply left alone rather than explicitly abandoned — it becomes visible again once
  `visibility_timeout` elapses and gets redelivered, the same at-least-once guarantee Service
  Bus's abandon gave before. `process_message()` now base64-decodes `msg.content` the same way
  the Function triggers do, and logs `msg.id` (Storage Queue's message id) instead of Service
  Bus's `msg.correlation_id`, which doesn't exist on this transport.
- **`core/config.py`** — `SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE`/`SERVICE_BUS_STEP_RESULT_QUEUE`
  → `AIRLOCK_STORAGE_ACCOUNT_NAME`/`AIRLOCK_STEP_RESULT_QUEUE_NAME`.
- **`services/health_checker.py`** / **`api/routes/health.py`** — `create_service_bus_status()` →
  `create_airlock_queue_status()`, now doing a lightweight `QueueClient.get_queue_properties()`
  call instead of opening and immediately closing a Service Bus receiver. Exception handling
  moved from `ServiceBusConnectionError`/`ServiceBusAuthenticationError` to
  `azure.core.exceptions.ServiceRequestError`/`ClientAuthenticationError`. The health payload's
  `service` label changed from `"Service Bus"` to `"Airlock Queue"`
  (`strings.SERVICE_BUS` → `strings.AIRLOCK_QUEUE`, similarly for the `_NOT_RESPONDING`/
  `_AUTHENTICATION_ERROR` variants).
- **`resources/strings.py`** — the four `STEP_RESULT_*` message strings that said "Service bus
  message of step result..." reworded to "step_result message..." — cosmetic, but they were
  actively misleading once nothing here touches Service Bus. `SERVICE_BUS_GENERAL_ERROR_MESSAGE`
  (used by `resource_helpers.py` for the provisioning queue) is unrelated pre-existing debt and
  was left alone.
- **`requirements.txt`** — removed `azure-servicebus==7.14.3` (confirmed unused anywhere else in
  `services/api`), added `azure-storage-queue==12.17.0`.
- **`services/logging.py`** — removed the now-dead `azure.servicebus.*` logger-noise suppression
  entries (the `uamqp`/`azure.eventhub` entries alongside them are unrelated pre-existing cruft,
  left as-is).

## Ordering guarantees — unaffected

None of the five airlock queues ever used Service Bus sessions (`requires_session`) — confirmed
in Terraform (`service_bus.tf` never set it) and in application code (no session-aware receive
anywhere). Ordering across a single request's lifecycle is enforced causally instead: each stage
processes one message, emits an EventGrid event, which lands in the next queue and triggers the
next stage — never by relying on FIFO delivery. Different requests are fully independent, keyed
by `request_id`/container name. `airlock_request_status_update.py`'s own
`if airlock_request.status == current_status` guard additionally makes an out-of-order or
duplicate delivery a no-op rather than a correctness problem. Storage Queues' best-effort FIFO
loses nothing here.

## Verification performed

- `services/airlock-processor`: full test suite (24 tests) passes, including
  `test_status_change_queue_trigger.py` rewritten to build `azure.functions.queue.QueueMessage`
  fixtures (base64-encoded, matching what EventGrid actually delivers) in place of
  `ServiceBusMessage`.
- `services/api`: `test_airlock_request_status_update.py`, `test_health_checker.py`,
  `test_health.py` all updated and passing. Full `tests_ma/` suite run — all failures traced to
  a pre-existing, unrelated `pytest-asyncio` version incompatibility (class-scoped fixtures
  defined as instance methods) affecting several files this migration never touched
  (`test_airlock.py`, `test_workspaces.py`, `test_shared_services.py`,
  `test_airlock_request_repository.py`).
- `ruff check` clean across both services. `pyright` findings in touched files all trace to
  pre-existing code paths (not introduced by this change) — `services/api` isn't pyright-gated in
  CI (only `services/resource-processor` is).
- Repo-wide grep for `azure.servicebus`, `ServiceBusClient`, `ServiceBusMessage`,
  `serviceBusTrigger`, `SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE`, `SERVICE_BUS_STEP_RESULT_QUEUE`,
  and `azurerm_servicebus` across `services/api`, `services/airlock-processor`,
  `core/terraform/airlock`, `core/terraform/api-webapp`, and
  `templates/workspaces/base/terraform/airlock` — zero remaining hits.

## Rollout

1. Deploy core (Terraform + both service images). Storage Queues and their EventGrid routing go
   live for the core-level `blob_created` sources (`import_inprogress`, `import_rejected`,
   `import_blocked`, `export_approved`) immediately.
2. **Upgrade existing deployed workspaces** to `opentre-workspace-base` v1.0.1 — their own
   `blob_created` routing (`import_approved`, `export_inprogress`, `export_rejected`,
   `export_blocked`) lives in workspace-level Terraform state and won't move until each
   workspace's bundle is re-applied. Until upgraded, those four sources keep routing to the
   (still-existing) Service Bus topic, which the Airlock Function App is no longer listening on
   — import/export requests reaching those specific stages in an un-upgraded workspace will stall
   silently until the upgrade runs.
3. No data migration needed — these queues hold transient in-flight state only, same rationale as
   the provisioning-queue migration.
4. **Done** — see "Service Bus namespace removal" below. The namespace, its remaining
   provisioning-queue resources, and `airlock_notification`'s dependency on it are all gone.

---

## Service Bus namespace removal (2026-07-20)

With both halves of the original replacement plan built (this doc's Storage Queue migration, and
`workspacequeue`/`deploymentstatus` → Postgres per
[`docs/database/AZURETRE_QUEUE_MIGRATION.md`](../database/AZURETRE_QUEUE_MIGRATION.md)), nothing
in the application code talked to Service Bus anymore. The namespace itself, however, was still
standing in Terraform — along with several loose ends this follow-up cleaned up:

- **`core/terraform/servicebus/`** (the whole module: namespace, its two dead
  `workspacequeue`/`service_bus_deployment_status_update_queue` queues, private endpoint, private
  DNS zone + link, diagnostic setting) — deleted, and the `module "servicebus"` block removed from
  `core/terraform/main.tf`.
- **Stale wiring in `core/terraform/main.tf`** — the `api-webapp` module call was still passing
  `servicebus_namespace_id`, `service_bus_namespace_fqdn`, and
  `servicebus_airlock_step_result_queue_name = module.airlock.service_bus_step_result_queue_name`
  (an output that no longer existed after this doc's own Storage Queue migration renamed it to
  `airlock_step_result_queue_name`). This was already broken — a leftover from an incomplete
  rewire — and would have failed `terraform validate`. Fixed as part of this cleanup.
- **`SERVICE_BUS_RESOURCE_REQUEST_QUEUE` / `SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE`** app
  settings on the API web app — dead settings pointing at the two provisioning queues Python
  stopped reading in the Cosmos→Postgres queue migration; removed along with their
  `servicebus_workspace_queue_name`/`servicebus_deployment_status_update_queue_name` variables.
- **`airlock_notification`'s Service Bus role** (`azurerm_role_assignment.servicebus_sender_airlock_notification`
  in `core/terraform/airlock/eventgrid_topic_roles.tf`) — removed. This is the one **behavioural**
  change here, not pure cleanup: this role granted the `airlock_notification` EventGrid topic's
  managed identity `Azure Service Bus Data Sender` on the namespace, presumably so an external
  subscriber could point an EventGrid subscription at a Service Bus destination authenticated via
  that identity. No such subscription exists in this repo (external/out-of-scope, per this doc's
  original note), so nothing here today depended on it — but if any external consumer *was* using
  that pre-wired role, they'll need a different delivery mechanism (e.g. their own
  storage-queue/webhook endpoint) since Service Bus is no longer available as a destination.
- **`AirlockNotificationSubnet`** — deleted from `core/terraform/network/network.tf` along with its
  output and address-space local. Its only purpose was hosting the Service Bus namespace's
  `network_rules` entry (`airlock_notification_subnet_id` in the old `servicebus` module); nothing
  else referenced it. The freed `/24` slice (`core_services_vnet_subnets[8]`) is marked `FREE` in
  `network/locals.tf`, consistent with the two blocks already marked free from earlier layout.
- **`Microsoft.ServiceBus` subnet service endpoint** — removed from `AirlockEventsSubnet` (the one
  other subnet that had it), now that nothing in that subnet talks to Service Bus.
- **Cosmetic**: `core/terraform/azure-monitor/query.tf`'s API log query dropped its
  `AMQP error occurred:` and `azure/servicebus/aio` noise filters — both were suppressing log spam
  from the old Service Bus SDK client, which no longer runs.

Verified with a repo-wide case-insensitive grep for `servicebus`/`service_bus`/"service bus" across
`core/terraform` and `templates` — zero hits outside one explanatory comment in
`network/locals.tf`. No Terraform binary was available in this environment to run
`terraform validate`/`plan`; cross-checked manually instead — every module call's arguments now
match its `variables.tf` exactly (no missing-required or passed-but-undeclared variables), and no
`var.`/`module.X.Y` reference across the touched files points at anything no longer declared.
**This has not been applied (`terraform apply`) or plan-verified against real Azure state — do
that before relying on it in a live environment.**
