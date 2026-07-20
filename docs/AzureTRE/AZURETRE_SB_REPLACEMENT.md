# AzureTRE — Service Bus Removal: Implementation Sketch

> Written 2026-06-08.
>
> **Scope:** Remove Azure Service Bus Premium entirely. Replace the two provisioning queues with
> Azure SQL (`UPDLOCK, ROWLOCK, READPAST`). Replace the five Airlock queues/topic with Azure
> Storage Queues. CosmosDB (both SQL and MongoDB) is **unchanged**.
>
> **Saving: ~$668/month** (Service Bus Premium 1MU). One-time implementation effort: ~6.5 days.
>
> **Status: both parts now implemented, and Part 3 (cleanup) is also done — this doc is a
> historical sketch only.** Part 1 (provisioning queues) shipped against Postgres, not Azure SQL
> as originally proposed here — see
> [`docs/database/AZURETRE_QUEUE_MIGRATION.md`](../database/AZURETRE_QUEUE_MIGRATION.md). Part 2
> (Airlock) shipped as sketched, with two corrections found during implementation, and the Service
> Bus namespace itself (plus `airlock_notification`'s dependency on it, and the never-removed
> provisioning-queue Terraform resources) was removed on 2026-07-20 — see
> [`AZURETRE_AIRLOCK_QUEUE_MIGRATION.md`](AZURETRE_AIRLOCK_QUEUE_MIGRATION.md)'s "Service Bus
> namespace removal" section for exactly what changed.

---

## What Goes Away vs What Stays

| Component | Before | After |
| --- | --- | --- |
| `azurerm_servicebus_namespace.sb` (Premium) | exists | **deleted** |
| SB private endpoint + private DNS zone | exists | **deleted** |
| `workspacequeue` (session queue) | SB Premium | **Azure SQL** `deployment_requests` table |
| `deploymentstatus` (session queue) | SB Premium | **Azure SQL** `deployment_statuses` table |
| `step_result` queue (airlock) | SB Premium | **Azure Storage Queue** |
| `status_changed` queue (airlock) | SB Premium | **Azure Storage Queue** |
| `scan_result` queue (airlock) | SB Premium | **Azure Storage Queue** |
| `data_deletion` queue (airlock) | SB Premium | **Azure Storage Queue** |
| `blob_created` topic + subscription (airlock) | SB Premium | **Azure Storage Queue** |
| CosmosDB SQL (TRE state) | exists | **unchanged** |
| CosmosDB MongoDB (Porter) | exists | **unchanged** |

---

## One Notable Finding

The Resource Processor Dockerfile already installs `porter-azure` v1.2.4 — but only uses it
for the `azure.keyvault` secrets plugin. The MongoDB plugin handles storage. The `config.yaml`
in `resource_processor/vmss_porter/config.yaml` confirms this. No change needed there.

---

## Part 1: Azure SQL Queue (replaces `workspacequeue` + `deploymentstatus`)

### Why Azure SQL

Azure SQL is the natural choice for a Microsoft-stack product:
- Native Entra ID / Managed Identity authentication — no connection string secret needed
- Private endpoint support (`privatelink.database.windows.net`)
- **Basic DTU tier** is the right fit for a low-volume queue workload: fixed, predictable cost,
  no cold-start latency, always available
- T-SQL `UPDLOCK + ROWLOCK + READPAST` gives competing-consumer queue semantics, equivalent to
  the `FOR UPDATE SKIP LOCKED` pattern

**Estimated cost:** Azure SQL Basic (5 DTU, 2 GB) is approximately **$5/month**. Standard S0
(10 DTU) is ~$15/month if more headroom is needed. Both are a fraction of the $668/month saved.

### 1a. New Terraform: `core/terraform/azuresql.tf`

```hcl
resource "azurerm_mssql_server" "queue_db" {
  name                         = "sql-${var.tre_id}"
  resource_group_name          = azurerm_resource_group.core.name
  location                     = azurerm_resource_group.core.location
  version                      = "12.0"
  minimum_tls_version          = "1.2"
  public_network_access_enabled = false

  # Deployer identity (CI/CD SP or local user) is the AD admin — no SQL password anywhere
  azuread_administrator {
    login_username              = "TRE Deployer"
    object_id                   = data.azurerm_client_config.current.object_id
    azuread_authentication_only = true
  }

  tags = local.tre_core_tags
  lifecycle { ignore_changes = [tags] }
}

resource "azurerm_mssql_database" "queue" {
  name        = "trequeue"
  server_id   = azurerm_mssql_server.queue_db.id
  sku_name    = "Basic"   # 5 DTU, 2 GB max — sufficient for a low-volume queue workload
  max_size_gb = 2

  tags = local.tre_core_tags
  lifecycle { ignore_changes = [tags] }
}

resource "azurerm_private_dns_zone" "azuresql" {
  name                = module.terraform_azurerm_environment_configuration.private_links["privatelink.database.windows.net"]
  resource_group_name = azurerm_resource_group.core.name
  lifecycle { ignore_changes = [tags] }
}

resource "azurerm_private_dns_zone_virtual_network_link" "azuresqllink" {
  name                  = "azuresqllink"
  resource_group_name   = azurerm_resource_group.core.name
  private_dns_zone_name = azurerm_private_dns_zone.azuresql.name
  virtual_network_id    = module.network.core_vnet_id
  lifecycle { ignore_changes = [tags] }
}

resource "azurerm_private_endpoint" "sqlpe" {
  name                = "pe-sql-${var.tre_id}"
  location            = azurerm_resource_group.core.location
  resource_group_name = azurerm_resource_group.core.name
  # Placed in shared_subnet — consistent with the Cosmos DB private endpoint pattern
  subnet_id           = module.network.shared_subnet_id
  tags                = local.tre_core_tags

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [azurerm_private_dns_zone.azuresql.id]
  }

  private_service_connection {
    name                           = "psc-sql-${var.tre_id}"
    private_connection_resource_id = azurerm_mssql_server.queue_db.id
    is_manual_connection           = false
    subresource_names              = ["sqlServer"]
  }

  lifecycle { ignore_changes = [tags] }
}

# Transparent Data Encryption — Microsoft-managed key by default;
# CMK when enable_cmk_encryption = true (consistent with other TRE resources)
resource "azurerm_mssql_server_transparent_data_encryption" "queue_db" {
  server_id        = azurerm_mssql_server.queue_db.id
  key_vault_key_id = var.enable_cmk_encryption ? azurerm_key_vault_key.tre_encryption[0].versionless_id : null
}

resource "azurerm_monitor_diagnostic_setting" "sql" {
  name                       = "diagnostics-sql-${var.tre_id}"
  target_resource_id         = "${azurerm_mssql_server.queue_db.id}/databases/trequeue"
  log_analytics_workspace_id = module.azure_monitor.log_analytics_workspace_id

  enabled_log { category = "SQLInsights" }
  enabled_log { category = "AutomaticTuning" }
  enabled_log { category = "QueryStoreRuntimeStatistics" }
  enabled_log { category = "Errors" }

  enabled_metric { category = "Basic" }

  lifecycle { ignore_changes = [log_analytics_destination_type] }
}

resource "azurerm_mssql_server_extended_auditing_policy" "queue_db" {
  server_id                               = azurerm_mssql_server.queue_db.id
  log_monitoring_enabled                  = true
  retention_in_days                       = 90
}
```

**Authentication:** Both the API App Service and the VMSS connect via their Managed Identities,
each granted only `db_datareader + db_datawriter` — least-privilege for runtime. The deployer
identity (CI/CD service principal or local user) is set as SQL AD admin, giving it rights to run
`CREATE USER FROM EXTERNAL PROVIDER` and DDL. No SQL password is needed anywhere.

### 1b. Database bootstrap script

This mirrors the existing `kv_add_network_exception.sh` / `kv_remove_network_exception` pattern.
The SQL server has `public_network_access_enabled = false` permanently in Terraform. The bootstrap
script temporarily overrides this, does its work, then restores private-only access via a bash
`trap` on exit — the same guarantee the Key Vault script provides.

`CREATE USER FROM EXTERNAL PROVIDER` requires a direct TDS connection (port 1433), not an ARM
API call, so it cannot be done through Terraform's provider alone. GitHub-hosted Ubuntu runners
have outbound 1433 available. For VNet-integrated private runners (`PRIVATE_AGENT_SUBNET_ID`
set), the script adds a VNet rule instead of an IP rule — public access still toggles but the
connection arrives through the VNet rule.

**`devops/scripts/sql_add_network_exception.sh`** (source this; the trap fires on the sourcing
script's exit):

```bash
#!/bin/bash
source "$(dirname "${BASH_SOURCE[0]}")/bash_trap_helper.sh"

function sql_add_network_exception() {
  local SQL_SERVER="sql-${TRE_ID}"
  local RG="rg-${TRE_ID}"
  local MY_IP
  MY_IP=$(curl -s https://ipv4.icanhazip.com)

  echo "Enabling public access on SQL server ${SQL_SERVER}..."
  az sql server update --name "${SQL_SERVER}" --resource-group "${RG}" \
    --enable-public-network true --output none

  if [[ -n "${PRIVATE_AGENT_SUBNET_ID:-}" ]]; then
    az sql server vnet-rule create --name bootstrap-runner \
      --server "${SQL_SERVER}" --resource-group "${RG}" \
      --subnet "${PRIVATE_AGENT_SUBNET_ID}" --output none
  else
    az sql server firewall-rule create --name bootstrap-runner \
      --server "${SQL_SERVER}" --resource-group "${RG}" \
      --start-ip-address "${MY_IP}" --end-ip-address "${MY_IP}" --output none
  fi

  local ATTEMPT=1
  until sqlcmd -S "${SQL_FQDN}" -d master \
      --authentication-method=ActiveDirectoryDefault -Q "SELECT 1" &>/dev/null; do
    [[ $ATTEMPT -ge 10 ]] && { echo "SQL server unreachable after ${ATTEMPT} attempts"; exit 1; }
    echo " Waiting for firewall rule to take effect (${ATTEMPT}/10)..."
    sleep 5; ((ATTEMPT++))
  done
  echo "SQL server ${SQL_SERVER} is accessible."
}

function sql_remove_network_exception() {
  local SQL_SERVER="sql-${TRE_ID}"
  local RG="rg-${TRE_ID}"
  echo "Removing SQL network exception and disabling public access..."
  az sql server firewall-rule delete --name bootstrap-runner \
    --server "${SQL_SERVER}" --resource-group "${RG}" --output none 2>/dev/null || true
  az sql server vnet-rule delete --name bootstrap-runner \
    --server "${SQL_SERVER}" --resource-group "${RG}" --output none 2>/dev/null || true
  az sql server update --name "${SQL_SERVER}" --resource-group "${RG}" \
    --enable-public-network false --output none
  echo "SQL server back to private access."
}

add_exit_trap "sql_remove_network_exception"
sql_add_network_exception "$@"
```

**`devops/scripts/sql_bootstrap.sh`:**

```bash
#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/sql_add_network_exception.sh"

SQL_FQDN="sql-${TRE_ID}.database.windows.net"
DB_NAME="trequeue"
API_IDENTITY="id-api-${TRE_ID}"
VMSS_IDENTITY="vmss-${TRE_ID}"   # match actual VMSS identity name in Terraform

sqlcmd -S "${SQL_FQDN}" -d "${DB_NAME}" \
  --authentication-method=ActiveDirectoryDefault -Q "
-- Managed identity users (idempotent)
IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = '${API_IDENTITY}')
    CREATE USER [${API_IDENTITY}] FROM EXTERNAL PROVIDER;
ALTER ROLE db_datareader ADD MEMBER [${API_IDENTITY}];
ALTER ROLE db_datawriter ADD MEMBER [${API_IDENTITY}];

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = '${VMSS_IDENTITY}')
    CREATE USER [${VMSS_IDENTITY}] FROM EXTERNAL PROVIDER;
ALTER ROLE db_datareader ADD MEMBER [${VMSS_IDENTITY}];
ALTER ROLE db_datawriter ADD MEMBER [${VMSS_IDENTITY}];

-- Schema
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'deployment_requests')
BEGIN
    CREATE TABLE dbo.deployment_requests (
        id              UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
        resource_id     UNIQUEIDENTIFIER NOT NULL,
        operation_id    UNIQUEIDENTIFIER NOT NULL,
        step_id         NVARCHAR(100)    NOT NULL,
        action          NVARCHAR(50)     NOT NULL,
        payload         NVARCHAR(MAX)    NOT NULL,
        status          NVARCHAR(20)     NOT NULL DEFAULT 'pending',
        created_at      DATETIMEOFFSET   NOT NULL DEFAULT GETUTCDATE(),
        lock_expires_at DATETIMEOFFSET   NULL,
        CONSTRAINT chk_requests_payload CHECK (ISJSON(payload) = 1)
    );
    CREATE INDEX IX_deployment_requests_dequeue
        ON dbo.deployment_requests (status, resource_id, created_at);
END;

IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'deployment_statuses')
BEGIN
    CREATE TABLE dbo.deployment_statuses (
        id           UNIQUEIDENTIFIER PRIMARY KEY DEFAULT NEWID(),
        operation_id UNIQUEIDENTIFIER NOT NULL,
        step_id      NVARCHAR(100)    NOT NULL,
        resource_id  UNIQUEIDENTIFIER NOT NULL,
        status       NVARCHAR(50)     NOT NULL,
        message      NVARCHAR(MAX)    NULL,
        outputs      NVARCHAR(MAX)    NULL,
        consumed     BIT              NOT NULL DEFAULT 0,
        created_at   DATETIMEOFFSET   NOT NULL DEFAULT GETUTCDATE(),
        CONSTRAINT chk_statuses_outputs CHECK (outputs IS NULL OR ISJSON(outputs) = 1)
    );
    CREATE INDEX IX_deployment_statuses_poll
        ON dbo.deployment_statuses (consumed, created_at);
END;

-- Periodic cleanup (30-day retention on completed rows)
DELETE FROM dbo.deployment_requests WHERE status   = 'done' AND created_at < DATEADD(DAY, -30, GETUTCDATE());
DELETE FROM dbo.deployment_statuses  WHERE consumed = 1      AND created_at < DATEADD(DAY, -30, GETUTCDATE());
"
echo "SQL bootstrap complete."
```

The script is fully idempotent — safe to run on every deploy. `sqlcmd` authenticates as the
deployer's Entra ID identity via `ActiveDirectoryDefault` (picks up the ambient `az login`
credential on the runner — the same service principal that ran Terraform).

**`sqlcmd` on the GitHub runner:** The new Go-based `sqlcmd` tool is available via:

```yaml
- name: Install sqlcmd
  run: |
    curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | sudo apt-key add -
    curl -fsSL https://packages.microsoft.com/config/ubuntu/$(lsb_release -rs)/prod.list \
      | sudo tee /etc/apt/sources.list.d/mssql-release.list
    sudo apt-get update && sudo apt-get install -y sqlcmd
```

Two tables mirror the two existing SB queues. The diff in application code is minimal.

### 1c. The T-SQL dequeue pattern

T-SQL does not have `FOR UPDATE SKIP LOCKED` syntax. The equivalent uses the `UPDLOCK`,
`ROWLOCK`, and `READPAST` hints. `READPAST` skips rows that are locked by another transaction
(rather than blocking), which is the key behaviour:

```sql
BEGIN TRANSACTION;

WITH cte AS (
    SELECT TOP 1 *
    FROM deployment_requests WITH (UPDLOCK, ROWLOCK, READPAST)
    WHERE status = 'pending'
      AND resource_id NOT IN (
          SELECT DISTINCT resource_id
          FROM deployment_requests
          WHERE status = 'processing'
            AND lock_expires_at > GETUTCDATE()
      )
    ORDER BY created_at
)
UPDATE cte
SET    status          = 'processing',
       lock_expires_at = DATEADD(HOUR, 2, GETUTCDATE())
OUTPUT INSERTED.*;

COMMIT;
```

`READPAST` skips a locked row and moves to the next one — so two worker processes racing for
the queue never block each other; they each claim a different job. `UPDLOCK` prevents a second
reader from reading the same row between the `SELECT` and the `UPDATE`. The `OUTPUT INSERTED.*`
clause returns the claimed row atomically, equivalent to PostgreSQL's `RETURNING *`.

### 1d. Changes to `core/terraform/servicebus.tf`

Delete (the whole file becomes deletable once Part 2 is also done):

- `azurerm_servicebus_queue.workspacequeue`
- `azurerm_servicebus_queue.service_bus_deployment_status_update_queue`
- `azurerm_servicebus_namespace.sb` — the whole Premium namespace
- `azurerm_private_dns_zone.servicebus`
- `azurerm_private_dns_zone_virtual_network_link.servicebuslink`
- `azurerm_private_endpoint.sbpe`
- `azurerm_monitor_diagnostic_setting.sb`

Add `SQL_SERVER_FQDN` and `SQL_DATABASE_NAME` (or a full connection string) to the API App
Service and VMSS environment variable blocks, plus `MANAGED_IDENTITY_CLIENT_ID` if it isn't
already present.

### 1e. Python driver — `aioodbc`

Azure SQL requires the **ODBC Driver 18 for SQL Server**. There is no pure-Python async driver
for SQL Server analogous to `asyncpg`. The standard approach is `aioodbc`, which wraps `pyodbc`
with an asyncio-compatible connection pool.

**Docker image changes** — both the API Dockerfile and the Resource Processor Dockerfile need
the ODBC driver added:

```dockerfile
# Add to Dockerfile (Debian/Ubuntu base)
RUN curl -fsSL https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor \
        -o /usr/share/keyrings/microsoft-prod.gpg \
    && curl -fsSL https://packages.microsoft.com/config/debian/12/prod.list \
        > /etc/apt/sources.list.d/mssql-release.list \
    && apt-get update \
    && ACCEPT_EULA=Y apt-get install -y msodbcsql18 unixodbc-dev --no-install-recommends
```

The Resource Processor already has a `scripts/` directory with `azure-cli.sh` and
`porter-v1.sh` install scripts — a `msodbcsql.sh` script following the same pattern is the
right place for this.

`aioodbc` parameter placeholders use `?` (ODBC style), not `$1`/`$2` (PostgreSQL style).

**Connection pool — `api_app/db/sql.py` (new file):**

`helpers.py` and `deployment_status_updater.py` both need to INSERT/SELECT from SQL, but
neither has access to the FastAPI `app` object. A module-level pool in `db/sql.py` — the same
pattern as `core/credentials.py` — gives both modules a shared accessor without circular imports:

```python
# api_app/db/sql.py
import aioodbc
from core import config
from services.logging import logger

_pool = None

async def init_pool():
    global _pool
    conn_str = (
        "DRIVER={ODBC Driver 18 for SQL Server};"
        f"SERVER={config.SQL_SERVER_FQDN};"
        f"DATABASE={config.SQL_DATABASE_NAME};"
        "Authentication=ActiveDirectoryMsi;"
        f"UID={config.MANAGED_IDENTITY_CLIENT_ID}"
    )
    _pool = await aioodbc.create_pool(dsn=conn_str, autocommit=False)
    logger.info("SQL connection pool created")

async def close_pool():
    global _pool
    if _pool:
        _pool.close()
        await _pool.wait_closed()

def get_pool():
    return _pool
```

`init_pool()` / `close_pool()` are called from `db/events.py` alongside the existing Cosmos
startup/shutdown. `get_pool()` is imported wherever a connection is needed.

The Resource Processor creates its own pool inside `runner()` (one pool per process) since it
uses `multiprocessing.Process` rather than FastAPI — no shared module state across processes.

### 1f. Changes to `api_app/`

**`api_app/core/config.py`** — add to the Service Bus section (replacing those vars at cleanup time):
```python
SQL_SERVER_FQDN: str = config("SQL_SERVER_FQDN", default="")
SQL_DATABASE_NAME: str = config("SQL_DATABASE_NAME", default="trequeue")
# MANAGED_IDENTITY_CLIENT_ID already exists in config.py — no change needed

# Airlock Storage Queue (replaces SERVICE_BUS_STEP_RESULT_QUEUE)
AIRLOCK_STORAGE_ACCOUNT_NAME: str = config("AIRLOCK_STORAGE_ACCOUNT_NAME", default="")
AIRLOCK_STEP_RESULT_QUEUE_NAME: str = config("AIRLOCK_STEP_RESULT_QUEUE_NAME", default="step-result")
```

**`api_app/db/events.py`** — add SQL pool init/close alongside existing Cosmos bootstrap:
```python
from db.sql import init_pool, close_pool

# In the lifespan or startup:
await init_pool()

# In shutdown:
await close_pool()
```

The actual pool object lives in `db/sql.py` (see section 1e) — `events.py` just drives its
lifecycle. This keeps the pool accessible to `helpers.py` and `deployment_status_updater.py`
via `from db.sql import get_pool` without touching the FastAPI `app` object.

**`api_app/service_bus/helpers.py`** — replace `send_deployment_message()` and remove all SB
imports. The `_send_message()` helper and SB client setup go away entirely:

```python
import json
from db.sql import get_pool
from services.logging import logger

async def send_deployment_message(content, correlation_id, session_id, action):
    payload = json.loads(content)
    async with get_pool().acquire() as conn:
        async with conn.cursor() as cur:
            await cur.execute(
                """
                INSERT INTO dbo.deployment_requests
                    (resource_id, operation_id, step_id, action, payload)
                VALUES (?, ?, ?, ?, ?)
                """,
                str(session_id),      # resource_id — was SB session_id
                str(correlation_id),  # operation_id
                payload["stepId"],
                action,
                content               # raw JSON string
            )
        await conn.commit()
    logger.info(f"Enqueued deployment request for resource {session_id}, action: {action}")
```

**`api_app/service_bus/deployment_status_updater.py`** — replace `receive_messages()`.
`process_message()` and `update_status_in_database()` are **unchanged** — still read/write
CosmosDB exactly as before. Only the transport loop changes:

```python
import json
import asyncio
from db.sql import get_pool
from services.logging import logger

async def receive_messages(self):
    while True:
        try:
            async with get_pool().acquire() as conn:
                async with conn.cursor() as cur:
                    # Single updater task — no competing consumer, so no READPAST needed.
                    # UPDLOCK prevents a duplicate read if this ever runs concurrently.
                    await cur.execute("""
                        SELECT TOP 10 *
                        FROM dbo.deployment_statuses WITH (UPDLOCK, ROWLOCK)
                        WHERE consumed = 0
                        ORDER BY created_at
                    """)
                    rows = await cur.fetchall()
                    if not rows:
                        await conn.rollback()
                        await asyncio.sleep(2)
                        continue
                    cols = [col[0] for col in cur.description]
                    for row in rows:
                        r = dict(zip(cols, row))
                        msg = DeploymentStatusUpdateMessage(
                            operationId=r["operation_id"],
                            stepId=r["step_id"],
                            id=r["resource_id"],
                            status=r["status"],
                            message=r["message"] or "",
                            outputs=json.loads(r["outputs"]) if r["outputs"] else []
                        )
                        success = await self.update_status_in_database(msg)
                        if success:
                            await cur.execute(
                                "UPDATE dbo.deployment_statuses SET consumed = 1 WHERE id = ?",
                                r["id"]
                            )
                await conn.commit()
        except Exception as e:
            logger.exception(f"Unknown exception in status updater. Will retry — {e}")
        await asyncio.sleep(2)
```

Note: no inline `BEGIN TRANSACTION` / `COMMIT` in SQL strings. With `aioodbc` and
`autocommit=False`, the transaction is implicit — Python's `conn.commit()` / `conn.rollback()`
manage the boundary. Mixing inline SQL `COMMIT` with Python-level transaction control causes
errors.

**`api_app/requirements.txt`** — add:
```text
aioodbc==3.1.0
```

Remove `azure-servicebus` only after Part 2 is also complete.

### 1g. Changes to `resource_processor/vmss_porter/runner.py`

Replace the SB session-acquisition loop with an Azure SQL poll. The Porter execution logic
inside `invoke_porter_action()` is **unchanged**.

**Critical:** a Porter run takes minutes. A DB connection must **not** be held open during
that time — it would exhaust the pool and hold locks. The pattern is: acquire a short-lived
connection to claim the job, commit and release it, run Porter with no connection held, then
acquire a new short-lived connection to write the result.

**`receive_message()` — after:**
```python
async def receive_message(pool, config: dict, keep_running=lambda: True):
    while keep_running():
        # ── Step 1: claim a job (short-lived connection) ──────────────────
        job = None
        async with pool.acquire() as conn:
            async with conn.cursor() as cur:
                await cur.execute("""
                    WITH cte AS (
                        SELECT TOP 1 *
                        FROM dbo.deployment_requests WITH (UPDLOCK, ROWLOCK, READPAST)
                        WHERE status = 'pending'
                          AND resource_id NOT IN (
                              SELECT DISTINCT resource_id
                              FROM dbo.deployment_requests
                              WHERE status = 'processing'
                                AND lock_expires_at > GETUTCDATE()
                          )
                        ORDER BY created_at
                    )
                    UPDATE cte
                    SET    status = 'processing',
                           lock_expires_at = DATEADD(HOUR, 2, GETUTCDATE())
                    OUTPUT INSERTED.*
                """)
                row = await cur.fetchone()
                if row is not None:
                    cols = [col[0] for col in cur.description]
                    job = dict(zip(cols, row))
            if job:
                await conn.commit()
            else:
                await conn.rollback()
        # ── Connection released here — Porter runs with no DB connection held ──

        if job is None:
            await asyncio.sleep(5)
            continue

        message = json.loads(job["payload"])

        # ── Step 2: run Porter (pool passed for status writes, not a connection) ──
        result = await invoke_porter_action(message, pool, config)

        # ── Step 3: mark done (new short-lived connection) ────────────────
        async with pool.acquire() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    "UPDATE dbo.deployment_requests SET status = ? WHERE id = ?",
                    "done" if result else "failed", job["id"]
                )
            await conn.commit()
```

**`invoke_porter_action()` — takes `pool` instead of `sb_client`; uses a new `send_status()`
helper that acquires its own short-lived connection for each write:**

```python
async def send_status(pool, msg_body: dict, status: str, message: str, outputs=None):
    async with pool.acquire() as conn:
        async with conn.cursor() as cur:
            await cur.execute(
                """
                INSERT INTO dbo.deployment_statuses
                    (operation_id, step_id, resource_id, status, message, outputs)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                msg_body["operationId"],
                msg_body["stepId"],
                msg_body["id"],
                status,
                message,
                json.dumps(outputs) if outputs else None
            )
        await conn.commit()


async def invoke_porter_action(msg_body: dict, pool, config: dict) -> bool:
    installation_id = msg_body["id"]
    action = msg_body["action"]
    logger.info(f"{action} action starting for {installation_id}...")

    await send_status(pool, msg_body, statuses.in_progress_status_string_for[action], "Job starting")

    is_custom_action = action not in ["install", "upgrade", "uninstall"]
    porter_command = await build_porter_command(config, msg_body, is_custom_action)
    returncode, _, err = await run_porter(porter_command, config)

    # ... existing error-handling and output-gathering logic unchanged ...

    await send_status(pool, msg_body, status_for_sb_message, status_message, outputs)
    return action_completed_without_error
```

**`runner()` — creates the pool (one pool per process, since runner uses `multiprocessing`):**
```python
async def runner(process_number: int, config: dict):
    with tracer.start_as_current_span(process_number):
        conn_str = (
            "DRIVER={ODBC Driver 18 for SQL Server};"
            f"SERVER={config['sql_server_fqdn']};"
            f"DATABASE={config['sql_database_name']};"
            "Authentication=ActiveDirectoryMsi;"
            f"UID={config['managed_identity_client_id']}"
        )
        pool = await aioodbc.create_pool(dsn=conn_str, autocommit=False)
        try:
            await receive_message(pool, config)
        finally:
            pool.close()
            await pool.wait_closed()
```

**`resource_processor/vmss_porter/requirements.txt`** — add:
```text
aioodbc==3.1.0
```

Remove `azure-servicebus`.

**`resource_processor/shared/config.py`** — replace:
```python
# Before
config["deployment_status_queue"] = os.environ["SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE"]
config["resource_request_queue"]  = os.environ["SERVICE_BUS_RESOURCE_REQUEST_QUEUE"]
config["service_bus_namespace"]   = os.environ["SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE"]

# After
config["sql_server_fqdn"]            = os.environ["SQL_SERVER_FQDN"]
config["sql_database_name"]          = os.environ["SQL_DATABASE_NAME"]
config["managed_identity_client_id"] = os.environ["MANAGED_IDENTITY_CLIENT_ID"]
```

---

## Part 2: Storage Queues (replaces all five Airlock SB resources)

The Airlock Function App is already on **P1v3** and already creates private endpoints for
Blob, File, **Queue**, and Table on its internal storage account (`sa_airlock_processor_func_app`).
The infrastructure to support private Storage Queue access is already in place.

### 2a. New Terraform: `core/terraform/airlock/storage_queues.tf`

Create the five queues in the existing Function App storage account:

```hcl
locals {
  airlock_queue_names = [
    "step-result",
    "status-changed",
    "scan-result",
    "data-deletion",
    "blob-created",
  ]
}

resource "azurerm_storage_queue" "airlock" {
  for_each             = toset(local.airlock_queue_names)
  name                 = each.key
  storage_account_name = azurerm_storage_account.sa_airlock_processor_func_app.name
}
```

Storage Queue names must be lowercase with hyphens — matching the pattern used by the existing
account.

### 2b. Delete `core/terraform/airlock/service_bus.tf`

All five resources (`step_result`, `status_changed`, `scan_result`, `data_deletion` queues, and
`blob_created` topic + subscription) are deleted. They reference `var.airlock_servicebus` which
itself goes away when the SB namespace is removed.

Remove `var.airlock_servicebus` from `core/terraform/airlock/variables.tf` and all call sites
in the parent module.

### 2c. Update `core/terraform/airlock/eventgrid_topics.tf`

EventGrid subscriptions currently route to SB queues. Change each destination to the
corresponding Storage Queue. EventGrid natively supports Storage Queue as an endpoint type.

Example — the `status_changed` topic subscription:

```hcl
# Before
resource "azurerm_eventgrid_event_subscription" "status_changed" {
  ...
  service_bus_queue_endpoint {
    queue_id = azurerm_servicebus_queue.status_changed.id
  }
}

# After
resource "azurerm_eventgrid_event_subscription" "status_changed" {
  ...
  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = azurerm_storage_queue.airlock["status-changed"].name
  }
}
```

Repeat for `step_result`, `scan_result`, `data_deletion`, and the `blob_created` system topic
subscription (which currently routes to the SB topic — replace with `blob-created` queue).

**Important:** EventGrid delivers to Storage Queues using the storage account's access key or
an RBAC role. Add `Storage Queue Data Message Sender` role on the storage account for the
EventGrid system topic's managed identity:

```hcl
resource "azurerm_role_assignment" "eventgrid_queue_sender" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_system_topic.import_inprogress_blob.identity[0].principal_id
}
```

**API reads the `step_result` queue** (via `AirlockStatusUpdater` background thread). The API's
managed identity needs read/process rights on that same storage account:

```hcl
resource "azurerm_role_assignment" "api_step_result_queue_reader" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Reader"
  principal_id         = azurerm_user_assigned_identity.api_id.principal_id
}

resource "azurerm_role_assignment" "api_step_result_queue_processor" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Processor"
  principal_id         = azurerm_user_assigned_identity.api_id.principal_id
}
```

`Storage Queue Data Reader` covers `ListQueues`/`GetQueueProperties`; `Storage Queue Data Message Processor`
covers `ReceiveMessages`/`DeleteMessage` (the actual dequeue operations). Both are needed because
neither role alone grants the full set of operations required by the SDK.

### 2d. Update `core/terraform/airlock/airlock_processor.tf` — app settings

Remove all SB-related settings; add Storage Queue connection:

```hcl
# Remove these:
"SERVICEBUS_CONNECTION_NAME"                              = ...
"${local.servicebus_connection}__tenantId"                = ...
"${local.servicebus_connection}__clientId"                = ...
"${local.servicebus_connection}__credential"              = ...
"${local.servicebus_connection}__fullyQualifiedNamespace" = ...
"BLOB_CREATED_TOPIC_NAME"                                 = ...
"TOPIC_SUBSCRIPTION_NAME"                                 = ...

# Add these:
"AIRLOCK_STORAGE_QUEUE_CONNECTION__accountName" = azurerm_storage_account.sa_airlock_processor_func_app.name
"AIRLOCK_STORAGE_QUEUE_CONNECTION__credential"  = "managedidentity"
"AIRLOCK_STORAGE_QUEUE_CONNECTION__clientId"    = azurerm_user_assigned_identity.airlock_id.client_id
"BLOB_CREATED_QUEUE_NAME"                       = "blob-created"
```

Queue names for `status_changed`, `scan_result`, `data_deletion` are already in app settings
as `%AIRLOCK_STATUS_CHANGED_QUEUE_NAME%` etc — update their values to match the new hyphenated
Storage Queue names (`status-changed`, `scan-result`, `data-deletion`).

### 2e. Update each `function.json` — trigger binding

The output bindings (EventGrid) are **unchanged**. Only the input trigger changes.

**`BlobCreatedTrigger/function.json`** — before (SB topic):
```json
{
  "name": "msg",
  "type": "serviceBusTrigger",
  "topicName": "%BLOB_CREATED_TOPIC_NAME%",
  "subscriptionName": "%TOPIC_SUBSCRIPTION_NAME%",
  "connection": "%SERVICEBUS_CONNECTION_NAME%"
}
```

**After (Storage Queue):**
```json
{
  "name": "msg",
  "type": "queueTrigger",
  "direction": "in",
  "queueName": "%BLOB_CREATED_QUEUE_NAME%",
  "connection": "AIRLOCK_STORAGE_QUEUE_CONNECTION"
}
```

**`StatusChangedQueueTrigger/function.json`** — before:
```json
{
  "name": "msg",
  "type": "serviceBusTrigger",
  "queueName": "%AIRLOCK_STATUS_CHANGED_QUEUE_NAME%",
  "connection": "%SERVICEBUS_CONNECTION_NAME%"
}
```

**After:**
```json
{
  "name": "msg",
  "type": "queueTrigger",
  "direction": "in",
  "queueName": "%AIRLOCK_STATUS_CHANGED_QUEUE_NAME%",
  "connection": "AIRLOCK_STORAGE_QUEUE_CONNECTION"
}
```

Repeat identically for `ScanResultTrigger` and `DataDeletionTrigger` — the queue name env var
references stay the same, only `type` and `connection` change.

### 2f. Update each `__init__.py` — message body access

`ServiceBusMessage` exposes the body as `str(msg)`. `QueueMessage` exposes it as
`msg.get_body().decode()`. One-line change per function.

```python
# Before (every __init__.py)
message_body = json.loads(str(msg))

# After
message_body = json.loads(msg.get_body().decode())
```

### 2g. Update `api_app/service_bus/airlock_request_status_update.py`

This reads the `step_result` SB queue in the API. Replace with Storage Queue polling using the
`azure-storage-queue` SDK:

```python
# Before
receiver = service_bus_client.get_queue_receiver(
    queue_name=config.SERVICE_BUS_STEP_RESULT_QUEUE
)
async with receiver:
    received_msgs = await receiver.receive_messages(max_message_count=10, max_wait_time=1)
    for msg in received_msgs:
        complete_message = await self.process_message(msg)
        if complete_message:
            await receiver.complete_message(msg)
        else:
            await receiver.abandon_message(msg)

# After
from azure.storage.queue.aio import QueueClient
import base64

queue_client = QueueClient(
    account_url=f"https://{config.AIRLOCK_STORAGE_ACCOUNT_NAME}.queue.core.windows.net",
    queue_name=config.AIRLOCK_STEP_RESULT_QUEUE_NAME,
    credential=DefaultAzureCredential(managed_identity_client_id=config.MANAGED_IDENTITY_CLIENT_ID)
)
async with queue_client:
    # Storage Queue messages are base64-encoded by the Azure Functions runtime
    messages = queue_client.receive_messages(max_messages=10, visibility_timeout=60)
    async for msg in messages:
        body = base64.b64decode(msg.content).decode()
        complete_message = await self.process_message_body(body)
        if complete_message:
            await queue_client.delete_message(msg)
        # on failure: message reappears after visibility_timeout — same as SB abandon
```

Storage Queue uses a **visibility timeout** rather than SB's explicit lock/abandon. If
processing fails without deleting the message, it becomes visible again after the timeout
expires — same at-least-once delivery guarantee.

**`api_app/requirements.txt`** — add:
```text
azure-storage-queue==12.12.0
```

After this change, `azure-servicebus` is no longer used anywhere in the API and can be removed.

---

## Part 3: Clean Up

Once both parts are deployed and validated:

1. **Delete `core/terraform/servicebus.tf`** — the SB namespace and all its associated
   resources (private endpoint, DNS zone, diagnostic setting) go away entirely.

2. **Remove from `api_app/requirements.txt`:**
```text
   azure-servicebus==7.14.3
   ```

3. **Remove from `resource_processor/vmss_porter/requirements.txt`:**
```text
   azure-servicebus==7.14.3
   ```

4. **Remove from `api_app/core/config.py`:**
   ```python
   SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE
   SERVICE_BUS_RESOURCE_REQUEST_QUEUE
   SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE
   SERVICE_BUS_STEP_RESULT_QUEUE
   ```

5. **Remove `api_app/service_bus/` directory** and rename/restructure:
   - `helpers.py` → keep (contains `update_resource_for_step`, CosmosDB etag retry logic
     — no SB dependency; rename the module to `api_app/queue/helpers.py`)
   - `substitutions.py` → keep as-is (no SB dependency)
   - `resource_request_sender.py` → replace as shown above
   - `deployment_status_updater.py` → replace as shown above
   - `airlock_request_status_update.py` → replace as shown above

---

## Summary of Every File That Changes

### Terraform

| File | Change |
| --- | --- |
| `core/terraform/servicebus.tf` | Delete entire file (after both parts complete) |
| `core/terraform/azuresql.tf` | **New** — Azure SQL Serverless + private endpoint + DNS zone |
| `core/terraform/api-webapp.tf` | Add `SQL_SERVER_FQDN`, `SQL_DATABASE_NAME`, `MANAGED_IDENTITY_CLIENT_ID`; remove SB env vars |
| `core/terraform/resource_processor/vmss_porter/` | Same env var additions; remove SB env vars |
| `core/terraform/airlock/service_bus.tf` | Delete entire file |
| `core/terraform/airlock/storage_queues.tf` | **New** — 5 Storage Queue resources |
| `core/terraform/airlock/eventgrid_topics.tf` | Swap SB endpoint → Storage Queue endpoint on each subscription; add EventGrid role assignment |
| `core/terraform/airlock/airlock_processor.tf` | Remove SB app settings; add Storage Queue app settings |
| `core/terraform/airlock/variables.tf` | Remove `airlock_servicebus` variable |

### API (`api_app/`)

| File | Change |
| --- | --- |
| `core/config.py` | Add `SQL_SERVER_FQDN`, `SQL_DATABASE_NAME`; remove SB vars |
| `db/sql.py` | **New** — module-level SQL connection pool (`init_pool`, `close_pool`, `get_pool`) |
| `db/events.py` | Call `init_pool()` / `close_pool()` in lifespan alongside Cosmos bootstrap |
| `service_bus/helpers.py` | Replace `send_deployment_message()` with SQL insert; remove SB imports |
| `service_bus/deployment_status_updater.py` | Replace `receive_messages()` loop with SQL poll |
| `service_bus/airlock_request_status_update.py` | Replace SB receive with Storage Queue receive |
| `requirements.txt` | Add `aioodbc`, `azure-storage-queue`; remove `azure-servicebus` |
| `Dockerfile` (if exists) | Add ODBC Driver 18 installation |

### Resource Processor (`resource_processor/`)

| File | Change |
| --- | --- |
| `vmss_porter/runner.py` | Replace SB session acquire/send with SQL poll/insert |
| `vmss_porter/requirements.txt` | Add `aioodbc`; remove `azure-servicebus` |
| `vmss_porter/Dockerfile` | Add ODBC Driver 18 installation (via new `scripts/msodbcsql.sh`) |
| `shared/config.py` | Replace SB config vars with SQL connection vars |

### Airlock Processor (`airlock_processor/`)

| File | Change |
| --- | --- |
| `BlobCreatedTrigger/function.json` | `serviceBusTrigger` → `queueTrigger` |
| `BlobCreatedTrigger/__init__.py` | `str(msg)` → `msg.get_body().decode()` |
| `StatusChangedQueueTrigger/function.json` | `serviceBusTrigger` → `queueTrigger` |
| `StatusChangedQueueTrigger/__init__.py` | `str(msg)` → `msg.get_body().decode()` |
| `ScanResultTrigger/function.json` | `serviceBusTrigger` → `queueTrigger` |
| `ScanResultTrigger/__init__.py` | `str(msg)` → `msg.get_body().decode()` |
| `DataDeletionTrigger/function.json` | `serviceBusTrigger` → `queueTrigger` |
| `DataDeletionTrigger/__init__.py` | `str(msg)` → `msg.get_body().decode()` |

### Deployment Scripts (`devops/scripts/`)

| File | Change |
| --- | --- |
| `devops/scripts/sql_add_network_exception.sh` | **New** — temporarily opens SQL firewall for bootstrap; restores private-only on exit via trap |
| `devops/scripts/sql_bootstrap.sh` | **New** — creates managed identity users, schema DDL, periodic cleanup; run once per deploy |

---

## Ordering / Migration Notes

**Parts 1 and 2 can be developed in parallel** but should be deployed in sequence:

1. Deploy Part 1 (Azure SQL + provisioning queue code). The SB namespace still exists at
   this point — revoke the API's SB `Azure Service Bus Data Sender` role to force all new
   messages through SQL while the old SB resources are still there as a fallback.
2. Validate provisioning queue for 24–48 hours (deploy a workspace end-to-end).
3. Deploy Part 2 (Storage Queues + airlock code changes) once Part 1 is stable.
4. Validate airlock for 24–48 hours (submit an import request, watch it flow through).
5. Part 3 cleanup — remove SB namespace from Terraform.

**No data migration required.** The queues hold transient in-flight state only. Schedule
the cutover during a quiet period, or drain the SB queues first by waiting for all in-flight
operations to complete before switching.

---

## On Ordering Guarantees

The current SB provisioning queues use sessions (`session_id = resource_id`) to ensure
one-at-a-time processing per workspace. The `UPDLOCK + ROWLOCK + READPAST` pattern with the
`resource_id NOT IN (processing rows)` predicate gives exactly the same guarantee:

- One Resource Processor worker holds an update lock for a given `resource_id`
- Other workers hit `READPAST`, skip that row, and claim a job for a different `resource_id`
- If a worker crashes, `lock_expires_at` lapses and the job becomes claimable again

The current SB Airlock queues do **not** use sessions — no per-request ordering guarantee
exists today. Storage Queues are best-effort FIFO, which is the same practical guarantee at
tens of airlock requests per day.

---

## Rough Effort Estimate

| Task | Effort |
| --- | --- |
| Part 1 — Azure SQL terraform | 0.5 days |
| Part 1 — ODBC driver in Docker images | 0.5 days |
| Part 1 — API queue code | 1 day |
| Part 1 — Resource Processor queue code | 1 day |
| Part 1 — tests + validation | 1 day |
| Part 2 — Storage Queue terraform | 0.5 days |
| Part 2 — Airlock function.json + `__init__.py` | 0.5 days |
| Part 2 — API airlock status updater | 0.5 days |
| Part 2 — tests + validation | 1 day |
| Part 3 — cleanup, SB removal | 0.5 days |
| **Total** | **~7 developer-days** |
