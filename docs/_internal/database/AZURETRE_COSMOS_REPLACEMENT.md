# AzureTRE — CosmosDB & Service Bus Replacement Plan

> Written 2026-06-08. Based on full codebase analysis plus the AZURETRE_SUMMARY, AZURETRE_SUGGESTIONS, and AZURETRE_REDESIGN documents.
>
> This document covers the feasibility, implications, and concrete implementation plan for replacing Azure CosmosDB (both SQL and MongoDB APIs) and Azure Service Bus Premium with PostgreSQL and Azure Storage Queues.

---

## TL;DR

| Question | Answer |
|---|---|
| Can CosmosDB SQL be replaced? | **Yes** — clean repository abstraction, straightforward JSONB migration |
| Can CosmosDB MongoDB (Porter) be replaced? | **Partially — keep it.** The porter-azure blob plugin exists but is deprecated. MongoDB CosmosDB is cheap ($5–20/month serverless) and the pragmatic choice is to leave it alone. |
| Can Service Bus Premium be replaced? | **Yes** — PostgreSQL `FOR UPDATE SKIP LOCKED` gives identical session semantics |
| Can Airlock SB queues be replaced? | **Yes** — Azure Storage Queue triggers are a clean drop-in (confirmed: the Function App is already on P1v3 with private endpoints) |
| Is there a CosmosDB trigger in Airlock? | **No** — all Airlock triggers are Service Bus queue triggers |
| Is Service Bus Standard a viable interim? | **No** — SB Standard has no private endpoint support; you can't use it in a private network TRE |
| Estimated saving | ~$668/month (SB Premium) + ~$15/month (Cosmos SQL) = **~$683/month** |
| Implementation effort | 4–8 weeks for a focused developer |

---

## What Actually Exists Today (Correcting Assumptions)

Before diving into the plan, two important clarifications from reading the actual code:

### 1. Airlock does NOT use CosmosDB triggers

The airlock processor (`airlock_processor/`) is a set of Azure Functions. Every function is triggered by a **Service Bus queue**, not a CosmosDB trigger or change feed. The full chain is:

```
Blob upload to Storage Account
  → EventGrid system topic (blob created)
  → EventGrid subscription → Service Bus topic (blob_created)
  → Azure Function (BlobCreatedTrigger) — SB topic trigger
  → Function publishes EventGrid event → SB queue (step_result / status_changed)
  → Azure Function (StatusChangedQueueTrigger) — SB queue trigger
  → Function performs blob copy or status transition
  → Publishes to step_result EventGrid topic → SB queue
  → TRE API (AirlockStatusUpdater background thread) reads from step_result SB queue
  → Updates AirlockRequests in CosmosDB via repository layer
```

CosmosDB is only used as the **state store** (via the TRE API's `AirlockRequestRepository`), not as a trigger source. This makes the replacement considerably easier than if change-feed triggers were involved.

### 2. Porter uses MongoDB via a configured storage plugin, not hardcoded drivers

The Resource Processor does not contain any MongoDB driver code. Porter itself is what talks to MongoDB. It is configured via environment variables and the connection string is stored in Key Vault as `porter-db-connection-string`. This is significant because Porter's storage backend is pluggable — but see Component 1 for why the pragmatic answer is to keep CosmosDB MongoDB for Porter.

### 3. The Airlock Function App is already on P1v3 (not Consumption Plan)

Looking at `core/terraform/airlock/variables.tf`, the default SKU is `P1v3`. It is already VNet-integrated and already creates private endpoints for Blob, File, **Queue**, and Table
sub-resources on its internal storage account. This means switching the Airlock triggers from Service Bus to Storage Queues faces no Azure Functions hosting-plan
obstacles — the infrastructure pattern is already proven in the existing code.

---

## Component 1: Porter + CosmosDB MongoDB

### What Porter uses MongoDB for

Porter stores its installation state (bundle outputs, installation records, parameter sets, credential sets) in the MongoDB database named `porter`. This state is what allows Porter to:
- Know the current outputs of an installation (e.g., workspace VNet ID, storage account name)
- List/upgrade/uninstall existing installations
- Reference previous outputs in subsequent bundle runs

### The solution: Porter Azure Storage Plugin

Porter has an official first-party plugin called **`porter-azure`** that replaces the MongoDB storage backend with **Azure Blob Storage**. This is the correct solution — it requires no new Azure services (every TRE already has storage accounts) and is officially supported by Porter.

**How it works:**
- Porter state is stored as JSON blobs in an Azure Storage container
- The plugin uses the existing Azure Managed Identity (VMSS system-assigned identity)
- No separate database, no connection string secret management

**Configuration change:**

Current Porter home directory (`~/.porter/config.toml` or equivalent on the VMSS):
```toml
# Current: MongoDB storage plugin
default-storage = "mongodb-storage"

[[storage]]
name = "mongodb-storage"
plugin = "mongodb"

[storage.config]
url = "${PORTER_MONGODB_STORAGE_CONNECTION_STRING}"
```

Replacement:
```toml
# New: Azure Blob Storage plugin
default-storage = "azure-storage"

[[storage]]
name = "azure-storage"
plugin = "azure.storage"

[storage.config]
env = "AZURE_STORAGE_CONNECTION_STRING"
```

**Infrastructure changes required:**
1. Install `porter-azure` plugin in the VMSS Docker image (one additional `porter plugin install porter-azure` line in Dockerfile)
2. Add `AZURE_STORAGE_CONNECTION_STRING` environment variable to VMSS (pointing to existing TRE state storage account, or a dedicated container)
3. Create a `porter-state` container in the storage account
4. Remove `cosmos_mongo.tf` — the entire MongoDB CosmosDB account
5. Remove the `porter-db-connection-string` Key Vault secret
6. Remove the MongoDB private endpoint and DNS zone record

**One-time state migration:**

If there are existing Porter installations with state in MongoDB, they need to be migrated. Porter provides CLI tooling for this (`porter installations export` → `porter installations import`). For a clean deployment this is a non-issue.

**Saving:** ~$5–20/month (CosmosDB MongoDB serverless) + elimination of a MongoDB-specific private endpoint + DNS zone.

**Risk:** Low. The `porter-azure` plugin is maintained by the Porter project. The VMSS Managed Identity already has Storage permissions. The existing `statestore` storage account can host a `porter-state` container with no new Terraform resources beyond the container itself.

---

## Component 2: CosmosDB SQL API → PostgreSQL

### What CosmosDB SQL stores

Five containers in the `AzureTRE` database:
- `Resources` — workspaces, workspace services, user resources, shared services
- `Operations` — multi-step operation tracking with pipeline steps
- `ResourceTemplates` — registered Porter bundle templates (relatively static)
- `ResourceHistory` — append-only change history
- `AirlockRequests` — airlock request state and audit trail

All documents are flat JSON with `id` as both document ID and partition key. Queries are simple: filter by `resourceType`, `workspaceId`, `status`, `templateName` — exactly the use case for PostgreSQL JSONB.

### The repository abstraction

The existing code has a clean abstraction in `api_app/db/repositories/base.py`. The `BaseRepository` class wraps the Cosmos `ContainerProxy`. All concrete repositories (`ResourceRepository`, `OperationRepository`, etc.) extend this.

The methods to replace are:
- `read_item_by_id(item_id)` → `SELECT data FROM table WHERE id = $1`
- `create_item(item)` → `INSERT INTO table (id, data) VALUES ($1, $2)`
- `update_item_with_etag(item, etag)` → `UPDATE table SET data = $1, version = version + 1 WHERE id = $2 AND version = $3`
- `upsert_item(item)` → `INSERT ... ON CONFLICT (id) DO UPDATE SET data = $1`
- `delete_item(item_id)` → `DELETE FROM table WHERE id = $1`
- `query(query_str, parameters)` → SQL SELECT with JSONB operators

### Optimistic concurrency (etag) → PostgreSQL version column

CosmosDB uses HTTP ETags (`_etag` field) for optimistic concurrency. The current code pattern:
```python
# In base.py
await self.container.replace_item(
    item=item.id,
    body=item.dict(),
    etag=etag,
    match_condition=MatchConditions.IfNotModified  # raises CosmosAccessConditionFailedError if stale
)
```

PostgreSQL equivalent using a `version` integer column:
```sql
-- Schema
CREATE TABLE resources (
    id          UUID PRIMARY KEY,
    data        JSONB NOT NULL,
    version     BIGINT NOT NULL DEFAULT 0,
    updated_at  TIMESTAMPTZ DEFAULT NOW()
);

-- Optimistic update — returns 0 rows if version mismatch
UPDATE resources
SET data = $1, version = version + 1, updated_at = NOW()
WHERE id = $2 AND version = $3
RETURNING id, version;
```

In the repository layer, if `RETURNING` gives 0 rows, raise the same `TREException` that is currently raised on `CosmosAccessConditionFailedError`. The retry logic in `api_app/service_bus/helpers.py` (3 retries with re-read) continues to work unchanged.

The `version` integer replaces the CosmosDB `_etag` string. The Pydantic models that currently expose `etag: Optional[str]` fields would use `str(version)` to keep API compatibility.

### PostgreSQL table design

```sql
-- All five Cosmos containers map to two tables:
-- (Resources, Operations, Templates, History → each their own table for query performance)

CREATE TABLE resources (
    id              UUID PRIMARY KEY,
    resource_type   TEXT NOT NULL,         -- 'workspace', 'workspaceservice', etc.
    workspace_id    UUID,                  -- denormalized for common filter
    deployment_status TEXT,               -- denormalized for common filter
    data            JSONB NOT NULL,
    version         BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON resources (resource_type);
CREATE INDEX ON resources (workspace_id) WHERE workspace_id IS NOT NULL;
CREATE INDEX ON resources (deployment_status);
CREATE INDEX ON resources USING GIN (data jsonb_path_ops);

CREATE TABLE operations (
    id              UUID PRIMARY KEY,
    resource_id     UUID NOT NULL,
    status          TEXT,
    data            JSONB NOT NULL,
    version         BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON operations (resource_id);
CREATE INDEX ON operations (status);

CREATE TABLE resource_templates (
    id              UUID PRIMARY KEY,
    name            TEXT NOT NULL,
    version         TEXT NOT NULL,
    resource_type   TEXT NOT NULL,
    current         BOOLEAN NOT NULL DEFAULT FALSE,
    data            JSONB NOT NULL,
    schema_version  BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE UNIQUE INDEX ON resource_templates (name, version, resource_type);
CREATE INDEX ON resource_templates (name, current);

CREATE TABLE resource_history (
    id              UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    resource_id     UUID NOT NULL,
    data            JSONB NOT NULL,
    created_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON resource_history (resource_id);

CREATE TABLE airlock_requests (
    id              UUID PRIMARY KEY,
    workspace_id    UUID NOT NULL,
    status          TEXT NOT NULL,
    request_type    TEXT NOT NULL,        -- import/export
    created_by      UUID,
    data            JSONB NOT NULL,
    version         BIGINT NOT NULL DEFAULT 0,
    updated_at      TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON airlock_requests (workspace_id);
CREATE INDEX ON airlock_requests (status);
CREATE INDEX ON airlock_requests (created_by);
```

The denormalized columns (`resource_type`, `workspace_id`, `deployment_status`, etc.) avoid JSONB extraction on every query for the most common filters — keeping query plans simple and index-friendly.

### Code files that change

| File | Change |
|---|---|
| `api_app/db/repositories/base.py` | Replace `ContainerProxy` wrapper with `asyncpg` connection pool wrapper |
| `api_app/db/repositories/resource_repository.py` | SQL queries replacing Cosmos query strings |
| `api_app/db/repositories/operations_repository.py` | SQL queries |
| `api_app/db/repositories/airlock_request_repository.py` | SQL queries |
| `api_app/db/repositories/resource_template_repository.py` | SQL queries |
| `api_app/db/repositories/workspace_repository.py` | SQL queries |
| `api_app/db/repositories/workspace_service_repository.py` | SQL queries |
| `api_app/db/repositories/user_resource_repository.py` | SQL queries |
| `api_app/db/repositories/shared_service_repository.py` | SQL queries |
| `api_app/db/repositories/resource_history_repository.py` | SQL queries |
| `api_app/db/events.py` | Replace Cosmos client startup/shutdown with asyncpg pool startup/shutdown |
| `api_app/core/config.py` | Replace `COSMOSDB_ACCOUNT_URI` etc. with `DATABASE_URL` |
| `api_app/api/routes/migrations.py` | Drop or convert the Cosmos-specific migration helpers |
| `core/terraform/statestore.tf` | Delete (replaced by `postgres.tf`) |
| `core/terraform/postgres.tf` | New — Azure Database for PostgreSQL Flexible Server |

**Libraries:**
- Remove: `azure-cosmos` from `api_app/requirements.txt`
- Add: `asyncpg>=0.29` (or `psycopg[async,binary]>=3.1`) to `api_app/requirements.txt`

### Query translation examples

The most common Cosmos query patterns and their PostgreSQL equivalents:

```python
# Cosmos — filter workspaces by type
query = "SELECT * FROM c WHERE c.resourceType = @resourceType"
parameters = [{"name": "@resourceType", "value": "workspace"}]

# PostgreSQL equivalent
query = "SELECT data FROM resources WHERE resource_type = $1"
parameters = ["workspace"]
```

```python
# Cosmos — get resource by id (partition key = id)
await container.read_item(item=resource_id, partition_key=resource_id)

# PostgreSQL equivalent
await conn.fetchrow("SELECT data, version FROM resources WHERE id = $1", resource_id)
```

```python
# Cosmos — filter airlock requests by workspace and status
query = "SELECT * FROM c WHERE c.workspaceId = @workspaceId AND c.status = @status"

# PostgreSQL equivalent
query = "SELECT data FROM airlock_requests WHERE workspace_id = $1 AND status = $2"
```

The queries are simpler in SQL — no `@` parameter naming convention, no Cosmos SELECT quirks.

---

## Component 3: Service Bus Provisioning Queues → PostgreSQL

### Why Premium SKU is mandatory today

Both provisioning queues use `requires_session = true`:
- `workspacequeue` — session_id = `resource_id` (ensures one-at-a-time per workspace)
- `deploymentstatus` — session_id = `operation_id` (groups status updates per operation)

Sessions are a **Premium-only** feature. This alone forces ~$668/month.

### PostgreSQL `FOR UPDATE SKIP LOCKED` — exact replacement

The session-queue guarantee ("one consumer holds a session, others wait or pick different sessions") maps directly to PostgreSQL's row-level advisory locking pattern:

```sql
CREATE TABLE provisioning_queue (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    resource_id     UUID NOT NULL,            -- was: SB session_id
    operation_id    UUID NOT NULL,
    step_id         TEXT NOT NULL,
    action          TEXT NOT NULL,            -- install/upgrade/uninstall
    payload         JSONB NOT NULL,           -- full DeploymentStatusUpdateMessage
    status          TEXT NOT NULL DEFAULT 'pending',  -- pending/processing/done/failed
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),
    lock_expires_at TIMESTAMPTZ,
    error_message   TEXT,
    outputs         JSONB
);

CREATE INDEX ON provisioning_queue (status, resource_id, created_at);
```

**Dequeue pattern** (Resource Processor `runner.py` replacement):
```sql
-- Atomically claim the next pending job whose resource isn't already being worked on
WITH locked AS (
  SELECT id FROM provisioning_queue
  WHERE status = 'pending'
    AND resource_id NOT IN (
      SELECT DISTINCT resource_id FROM provisioning_queue
      WHERE status = 'processing'
        AND lock_expires_at > NOW()
    )
  ORDER BY created_at
  FOR UPDATE SKIP LOCKED
  LIMIT 1
)
UPDATE provisioning_queue
SET status = 'processing',
    lock_expires_at = NOW() + INTERVAL '2 hours',
    updated_at = NOW()
WHERE id = (SELECT id FROM locked)
RETURNING *;
```

This is a single atomic transaction. If two Resource Processor workers race to claim jobs:
- `FOR UPDATE` takes a row lock
- `SKIP LOCKED` means the second worker skips that row and tries the next one
- The `resource_id NOT IN (...)` subquery ensures different workspaces are processed concurrently but the same workspace is not

**The `deploymentstatus` queue becomes simpler:**

Currently, the Resource Processor sends status messages to the `deploymentstatus` SB queue, and the API's `DeploymentStatusUpdater` background thread receives them. This two-hop pattern was needed because SB sessions required a receiver to hold the session.

With PostgreSQL, the Resource Processor can **write directly to the `operations` table** (or a `status_updates` table polled by the API). The API's background polling thread becomes a simple SELECT:

```python
# Replaces DeploymentStatusUpdater SB receiver loop
async def poll_for_status_updates():
    while True:
        # Just query for operations updated by the resource processor
        updated_ops = await conn.fetch("""
            SELECT data, version FROM operations
            WHERE status IN ('deploying', 'deleting')
              AND updated_at > $1
        """, last_polled_at)
        for op in updated_ops:
            await handle_status_update(op)
        await asyncio.sleep(2)
```

Or even simpler: the Resource Processor can hit a lightweight internal API endpoint to report completion, bypassing the polling model entirely.

### Files that change for the provisioning queue

| File | Change |
|---|---|
| `api_app/service_bus/resource_request_sender.py` | Replace SB `ServiceBusSender` with asyncpg INSERT into `provisioning_queue` |
| `api_app/service_bus/deployment_status_updater.py` | Replace SB session receiver with DB poll loop |
| `api_app/service_bus/helpers.py` | Remove SB message helpers; keep retry logic |
| `resource_processor/vmss_porter/runner.py` | Replace SB session acquisition with `FOR UPDATE SKIP LOCKED` query |
| `resource_processor/shared/config.py` | Replace SB connection string config with DB URL |
| `core/terraform/servicebus.tf` | Remove `workspacequeue` and `deploymentstatus` queues (and namespace if airlock also migrated) |
| `core/terraform/postgres.tf` | New — add `provisioning_queue` table creation |

**Libraries (Resource Processor):**
- Remove: `azure-servicebus` from `resource_processor/requirements.txt` (or keep as a stub while migrating)
- Add: `asyncpg>=0.29` to `resource_processor/requirements.txt`

### Message schema migration

The current `DeploymentStatusUpdateMessage` Pydantic model stays unchanged. It just gets serialized into the `payload` JSONB column instead of a SB message body. The Resource Processor sends the same data structure, the API receives the same structure — the transport changes, not the payload.

---

## Component 4: Service Bus Airlock Queues → Azure Storage Queues

### Current airlock queue architecture

The airlock currently uses five SB resources on the Premium namespace:
- Queues: `step_result`, `status_changed`, `scan_result`, `data_deletion`
- Topic: `blob_created` (with one subscription for the airlock_processor Function App)

These are triggered by EventGrid subscriptions that route:
- Storage account blob events → `blob_created` SB topic
- Custom EventGrid topic events → respective SB queues

The Azure Function bindings are all `serviceBusTrigger` type (not CosmosDB triggers — see the correction at the top of this document).

### Replacement: Azure Storage Queues

Azure Storage Queues are:
- Free at this volume
- Supported natively by EventGrid as a destination type (no Terraform changes to EventGrid)
- Supported natively as Azure Functions trigger type (`queueTrigger`)
- Already in the TRE's existing storage accounts

The binding change per function is minimal. For example, `StatusChangedQueueTrigger/function.json`:

**Before:**
```json
{
  "bindings": [{
    "name": "msg",
    "type": "serviceBusTrigger",
    "direction": "in",
    "queueName": "%AIRLOCK_STATUS_CHANGED_QUEUE_NAME%",
    "connection": "SB_CONNECTION_STRING"
  }]
}
```

**After:**
```json
{
  "bindings": [{
    "name": "msg",
    "type": "queueTrigger",
    "direction": "in",
    "queueName": "%AIRLOCK_STATUS_CHANGED_QUEUE_NAME%",
    "connection": "AIRLOCK_STORAGE_CONNECTION_STRING"
  }]
}
```

The `__init__.py` code in each function receives the message body as a `func.QueueMessage` instead of `func.ServiceBusMessage`. The API is slightly different (`msg.get_body().decode()` vs `msg.get_body()`), but the JSON payload structure is unchanged.

### What changes in Terraform for Airlock

In `core/terraform/airlock/`:
- `service_bus.tf` — remove the 4 queues and 1 topic (and the SB namespace entirely if provisioning queues also migrated)
- `eventgrid_topics.tf` — change EventGrid subscription destinations from SB to Storage Queue
- New: add Storage Queue resources (containers in existing storage accounts, or a new dedicated airlock storage account)
- `airlock_processor.tf` — update Function App environment variables: remove SB connection string, add Storage connection string

### Alternative: Keep a Standard Service Bus for Airlock

If full replacement feels risky for the first iteration, the Airlock queues do **not** use sessions, meaning they can run on **Service Bus Standard SKU** (~$10/month vs $668/month for Premium). This is a much simpler change:
1. Change SB namespace SKU from Premium to Standard in `servicebus.tf`
2. Remove the provisioning session queues from SB (replace with PostgreSQL per Component 3)
3. Keep the 4 airlock queues + 1 topic on the Standard namespace

Saving: ~$658/month with minimal Airlock code change. The Airlock function code is unchanged; only the Terraform SKU changes.

This is the recommended **first step** for Airlock — switch the namespace to Standard — while the full Storage Queue migration is done as a follow-on.

### Files that change for Airlock queues (full Storage Queue migration)

| File | Change |
|---|---|
| `airlock_processor/StatusChangedQueueTrigger/function.json` | Change to `queueTrigger`, update connection |
| `airlock_processor/BlobCreatedTrigger/function.json` | Change to `queueTrigger` or direct blob trigger |
| `airlock_processor/ScanResultTrigger/function.json` | Change to `queueTrigger` |
| `airlock_processor/DataDeletionTrigger/function.json` | Change to `queueTrigger` |
| `airlock_processor/StatusChangedQueueTrigger/__init__.py` | `QueueMessage` API minor changes |
| `airlock_processor/BlobCreatedTrigger/__init__.py` | `QueueMessage` API minor changes |
| `airlock_processor/ScanResultTrigger/__init__.py` | `QueueMessage` API minor changes |
| `airlock_processor/DataDeletionTrigger/__init__.py` | `QueueMessage` API minor changes |
| `airlock_processor/requirements.txt` | Remove `azure-servicebus`, add `azure-storage-queue` |
| `core/terraform/airlock/service_bus.tf` | Remove queues/topic or entire file |
| `core/terraform/airlock/eventgrid_topics.tf` | Update subscription destinations to Storage Queue |

---

## The Porter MongoDB Problem — Deep Dive

This is the question that initially seemed hardest, but turns out to have the cleanest solution. Let's address it thoroughly.

### Why Porter uses MongoDB specifically

Porter's default storage plugin is MongoDB. When Porter stores an installation, it writes JSON documents like:
```json
{
  "name": "workspace-abc123",
  "namespace": "/",
  "bundle": "myacr.azurecr.io/bundles/workspace_base:0.18.0",
  "status": "succeeded",
  "outputs": {
    "azure_resource_group_name": "rg-tre-ws-abc123",
    "vnet_address_space": "10.1.0.0/24",
    ...
  }
}
```

These are the outputs that subsequent bundle runs need to reference (e.g., "when upgrading workspace abc123, pass in the existing VNet ID").

Porter's plugin system is documented and extensible. The **official first-party plugins** include:
- `mongodb` — default, requires MongoDB connection string
- `azure` — uses Azure Blob Storage for state + Azure Key Vault for secrets

### Using `porter-azure` plugin

The `porter-azure` plugin (`ghcr.io/getporter/porter-azure-plugin`) stores Porter state in Azure Blob Storage. This is the official replacement:

```toml
# ~/.porter/config.toml on the VMSS instances
schemaType = "Config"
schemaVersion = "1.0.1"

default-storage = "azure-blob"
default-storage-plugin = "azure.storage"

[[storage]]
  name = "azure-blob"
  plugin = "azure.storage"

  [storage.config]
    env = "AZURE_STORAGE_CONNECTION_STRING"
    container = "porter-state"
```

**Implementation steps:**

1. **Modify the VMSS Docker image** (`resource_processor/Dockerfile` or the base image build script):
   ```dockerfile
   # After existing Porter install line
   RUN porter plugin install azure --version v1.0.0
   ```

2. **Add Porter config to the image:**
   ```dockerfile
   COPY porter-config.toml /root/.porter/config.toml
   ```

3. **Terraform: add environment variable to VMSS** (`core/terraform/resource_processor/vmss_porter/`):
   ```hcl
   # In the VMSS Terraform, add to env vars:
   AZURE_STORAGE_CONNECTION_STRING = azurerm_storage_account.statestore.primary_connection_string
   # Or better: use Managed Identity + account name (no connection string needed):
   AZURE_STORAGE_ACCOUNT = azurerm_storage_account.statestore.name
   ```

   Porter's azure plugin supports Managed Identity (no connection string needed when running on Azure):
   ```toml
   [storage.config]
     account = "STORAGE_ACCOUNT_NAME_ENV_VAR"
   ```

4. **Create the `porter-state` container in the state storage account:**
   ```hcl
   resource "azurerm_storage_container" "porter_state" {
     name                  = "porter-state"
     storage_account_name  = azurerm_storage_account.statestore.name
     container_access_type = "private"
   }
   ```

5. **Remove `cosmos_mongo.tf`** — delete the file. Remove all its dependencies.

6. **Remove Key Vault secret** `porter-db-connection-string` — no longer needed.

7. **Remove private endpoint + DNS zone** for the MongoDB CosmosDB account.

### One catch: existing installations

If there are live workspaces with Porter installations in MongoDB, those records need to be migrated before switching plugins. Porter does not have a built-in migration tool between plugins, but the data is plain JSON and can be exported with:

```bash
# On a VMSS instance with access to MongoDB:
porter installations list --output json > installations.json
# Then on an instance with the new Azure Storage plugin:
# porter does not have a direct import, but you can reconstruct installation records
# by re-running porter's internal storage write APIs (or by scripting the JSON into blobs)
```

For a **new deployment** or a deployment where workspaces will be re-provisioned anyway, this is a non-issue. For live production systems, a one-time migration script is needed.

A practical approach: during the migration window, provision the new plugin alongside the old one, and re-run `porter upgrade` on each workspace (which re-writes the installation record to the new backend). Since workspace upgrades are idempotent, this is safe.

---

## Infrastructure Changes Summary

### Terraform files to create

| New File | Purpose |
|---|---|
| `core/terraform/postgres.tf` | Azure Database for PostgreSQL Flexible Server, private endpoint, DNS zone |
| `core/terraform/postgres_schema.tf` (or inline) | Schema creation via `null_resource` + `psql` or Flyway |

### Terraform files to delete

| File to Delete | What it provisions |
|---|---|
| `core/terraform/statestore.tf` | CosmosDB SQL account + database + containers |
| `core/terraform/cosmos_mongo.tf` | CosmosDB MongoDB account + database |

### Terraform files to modify

| File | Change |
|---|---|
| `core/terraform/servicebus.tf` | Remove `workspacequeue` and `deploymentstatus` queues; remove namespace if airlock migrated too; or downgrade to Standard SKU as first step |
| `core/terraform/airlock/service_bus.tf` | Remove queues/topic once Storage Queues are in place |
| `core/terraform/airlock/eventgrid_topics.tf` | Change subscription destinations to Storage Queue |
| `core/terraform/api-webapp.tf` | Update env vars: remove Cosmos URI/key, add PG connection string |
| `core/terraform/resource_processor/vmss_porter/` | Update env vars: add PG connection string, add Storage connection for Porter, remove SB connection string |
| `core/terraform/airlock/` (function app config) | Update env vars: remove SB connection, add Storage Queue connection |

### New PostgreSQL Terraform (outline)

```hcl
resource "azurerm_postgresql_flexible_server" "tre_db" {
  name                   = "psql-${var.tre_id}"
  resource_group_name    = var.resource_group_name
  location               = var.location
  version                = "16"
  delegated_subnet_id    = azurerm_subnet.resource_processor.id
  private_dns_zone_id    = azurerm_private_dns_zone.postgres.id
  administrator_login    = "treadmin"
  administrator_password = random_password.db_admin.result
  sku_name               = "B_Standard_B1ms"   # ~$15/month
  storage_mb             = 32768
  backup_retention_days  = 7
  geo_redundant_backup_enabled = false
  zone                   = "1"
}

resource "azurerm_postgresql_flexible_server_database" "tre" {
  name      = "azuretre"
  server_id = azurerm_postgresql_flexible_server.tre_db.id
  collation = "en_US.utf8"
  charset   = "utf8"
}
```

---

## Detailed Code Change Inventory

### api_app/ — full change list

```
api_app/
├── core/
│   └── config.py                    MODIFY — swap COSMOSDB_* vars for DATABASE_URL
├── db/
│   ├── repositories/
│   │   ├── base.py                  REWRITE — swap ContainerProxy for asyncpg pool
│   │   ├── resource_repository.py   MODIFY — SQL queries
│   │   ├── operations_repository.py MODIFY — SQL queries
│   │   ├── airlock_request_repo.py  MODIFY — SQL queries
│   │   ├── resource_template_repo.py MODIFY — SQL queries
│   │   ├── workspace_repository.py  MODIFY — SQL queries
│   │   ├── workspace_service_repo.py MODIFY — SQL queries
│   │   ├── user_resource_repository.py MODIFY — SQL queries
│   │   ├── shared_service_repo.py   MODIFY — SQL queries
│   │   └── resource_history_repo.py MODIFY — SQL queries (append-only, simple)
│   └── events.py                    MODIFY — asyncpg pool lifecycle (create/close)
├── service_bus/
│   ├── resource_request_sender.py   REWRITE — DB insert instead of SB send
│   ├── deployment_status_updater.py REWRITE — DB poll instead of SB receive
│   ├── airlock_request_status_update.py REWRITE — DB poll or keep SB Standard
│   ├── helpers.py                   MODIFY — remove SB helpers, keep retry logic
│   └── substitutions.py            KEEP UNCHANGED (parameter substitution logic)
└── requirements.txt                 MODIFY — remove azure-cosmos, add asyncpg
```

### resource_processor/ — full change list

```
resource_processor/
├── vmss_porter/
│   └── runner.py                    REWRITE main loop — swap SB receiver for DB poll
├── shared/
│   └── config.py                    MODIFY — swap SB connection config for DB URL
└── requirements.txt                 MODIFY — remove azure-servicebus, add asyncpg
```

### airlock_processor/ — full change list (full migration)

```
airlock_processor/
├── StatusChangedQueueTrigger/
│   ├── function.json                MODIFY — serviceBusTrigger → queueTrigger
│   └── __init__.py                  MINOR MODIFY — QueueMessage vs ServiceBusMessage API
├── BlobCreatedTrigger/
│   ├── function.json                MODIFY — serviceBusTrigger → queueTrigger
│   └── __init__.py                  MINOR MODIFY
├── ScanResultTrigger/
│   ├── function.json                MODIFY — serviceBusTrigger → queueTrigger
│   └── __init__.py                  MINOR MODIFY
├── DataDeletionTrigger/
│   ├── function.json                MODIFY — serviceBusTrigger → queueTrigger
│   └── __init__.py                  MINOR MODIFY
└── requirements.txt                 MODIFY — add azure-storage-queue
```

---

## Migration Strategy (Safest Order)

### Phase 1: Quick wins, no data migration (Week 1)

**1a. Downgrade Service Bus namespace to Standard SKU**

The single highest-impact, lowest-risk first step. Just change `sku` in `core/terraform/servicebus.tf` from `Premium` to `Standard`. This saves ~$658/month immediately.

*Catch:* You cannot downgrade Premium → Standard while session queues exist. The sequence is:
1. Drain existing SB messages (wait for in-flight operations to complete, or pause the TRE)
2. Delete the `workspacequeue` and `deploymentstatus` session queues from Terraform
3. Create them back without `requires_session = true` (temporarily, as a bridge)
4. Downgrade namespace to Standard

Actually, the cleanest path: change the namespace to Standard while **simultaneously** deploying the PostgreSQL queue replacement. The Standard namespace handles only the Airlock queues (which never needed Premium).

**1b. Switch Porter to Azure Storage plugin**

If no existing Porter installations need migration:
1. Modify VMSS image to install `porter-azure` and write `~/.porter/config.toml`
2. Apply Terraform to add `porter-state` storage container
3. Remove `cosmos_mongo.tf` from Terraform
4. `terraform destroy -target=...` on the MongoDB CosmosDB account

This is independently deployable and saves the MongoDB Cosmos account cost.

### Phase 2: Add PostgreSQL, migrate TRE state (Weeks 2–3)

1. Deploy `postgres.tf` — create the PostgreSQL Flexible Server
2. Write `BaseRepository` PostgreSQL implementation (keeping the Cosmos implementation as `CosmosBaseRepository` for rollback safety)
3. Implement a one-time data migration script: iterate all Cosmos documents → insert into PostgreSQL
4. Run migration script against a **copy** of production data, verify counts and spot-checks
5. Switch the `DATABASE_BACKEND` config variable from `cosmos` to `postgres` (with a feature flag)
6. Monitor API behaviour under PostgreSQL for 48 hours
7. Remove Cosmos SQL account from Terraform

### Phase 3: Replace Service Bus provisioning queues (Weeks 3–4)

1. Add `provisioning_queue` table to PostgreSQL schema
2. Rewrite `resource_request_sender.py` to INSERT into the queue table
3. Rewrite `deployment_status_updater.py` to poll the queue table
4. Rewrite Resource Processor `runner.py` `FOR UPDATE SKIP LOCKED` loop
5. Deploy both changes together (API + Resource Processor must be co-deployed)
6. Run the old and new queue systems in parallel for one week (write to both, read from new)
7. Remove old SB queue infrastructure

### Phase 4: Migrate Airlock queues (Weeks 5–6)

1. Create Azure Storage Queues for airlock events
2. Update EventGrid subscriptions to target Storage Queues
3. Update airlock Function App bindings from `serviceBusTrigger` to `queueTrigger`
4. Deploy updated Function App
5. Once validated: remove SB namespace entirely from Terraform
6. Delete the `servicebus.tf` file

---

## Risk Register

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Porter installations lost during plugin migration | Low | High | Export all installations before switching; test on non-prod first |
| Optimistic concurrency bugs in PostgreSQL layer | Medium | Medium | Port the existing 3-retry test pattern; add integration tests for concurrent updates |
| `FOR UPDATE SKIP LOCKED` deadlock under high concurrency | Low | Low | TRE volume (~1000 ops/day) is far below the threshold where this becomes a concern |
| EventGrid → Storage Queue message format differs from EventGrid → SB | Low | Medium | Verify message envelope in dev before prod; EventGrid payload is the same regardless of destination |
| Airlock Function `QueueMessage` vs `ServiceBusMessage` API differences | Low | Low | Well-documented; body access pattern is slightly different but trivial to fix |
| PostgreSQL schema migration during live service | Medium | High | Use Blue/Green approach — run old+new in parallel, switch by config flag |
| Azure Firewall rules blocking PostgreSQL private endpoint | Low | Low | PG uses port 5432 on internal VNet; firewall rules only apply to egress to internet |
| Porter's MongoDB state format not importable to Azure plugin | Medium | Medium | Manual re-provision of workspaces if needed; all Terraform is idempotent |

---

## Cost Impact

| Component | Before | After | Monthly Saving |
|---|---|---|---|
| Service Bus Premium (1 MU) | ~$668 | $0 | **$668** |
| CosmosDB SQL API (serverless) | ~$15 | $0 | **$15** |
| CosmosDB MongoDB API (serverless) | ~$15 | $0 | **$15** |
| PostgreSQL Flexible B1ms | $0 | ~$15 | −$15 |
| **Net monthly saving** | | | **~$683/month** |
| **Annual saving** | | | **~$8,200/year** |

If Service Bus Standard is kept for Airlock as an interim step rather than migrating to Storage Queues:

| Component | After Step 1–3 | Monthly Saving |
|---|---|---|
| Service Bus Standard (Airlock only) | ~$10 | $658 |
| CosmosDB SQL API | $0 | $15 |
| CosmosDB MongoDB API | $0 | $15 |
| PostgreSQL Flexible B1ms | ~$15 | −$15 |
| **Net monthly saving** | | **~$673/month** |

---

## Summary: What Makes This Tractable

The three questions you raised each have cleaner answers than expected:

**1. Porter + MongoDB:** Use the official `porter-azure` storage plugin. Porter stores its state in Azure Blob Storage (already deployed). Zero new Azure services, zero MongoDB anywhere. The change is in the Porter config file on the VMSS and one `porter-azure` plugin install in the Docker image. The MongoDB CosmosDB account is deleted entirely.

**2. Service Bus replacement:** The repository abstraction (`BaseRepository`) and the runner's processing loop are already well-separated from the transport. The PostgreSQL `FOR UPDATE SKIP LOCKED` pattern is a proven, exact semantic equivalent to SB session queues. The "deploymentstatus" queue becomes a direct PostgreSQL write from the Resource Processor — no second queue needed at all, since the RP can update the operations table directly. The biggest code change is `runner.py` (the session acquisition loop) and the `DeploymentStatusUpdater` background thread.

**3. Airlock triggers:** There are no CosmosDB triggers in the airlock. Every function is triggered by a Service Bus queue message. Replacing SB queues with Azure Storage Queues requires changing the `function.json` binding type (one field per function) and the message body access pattern in `__init__.py` (one line per function). The EventGrid subscriptions natively support Storage Queue as a destination — no intermediary needed. The entire Airlock migration is a small configuration change, not a logic change.

The recommended execution order: Phase 1 (Porter plugin swap + SB Premium → Standard) can be done in a day and saves ~$680/month immediately. The rest of the migration is then incremental with no further urgency pressure.
