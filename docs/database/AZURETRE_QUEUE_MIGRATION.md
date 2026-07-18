# AzureTRE — Provisioning Queues: Service Bus → PostgreSQL

> Written 2026-07-18.
>
> **Scope:** Replace only the two provisioning queues — `workspacequeue` and `deploymentstatus`
> — with a new database on the existing PostgreSQL Flexible Server. The five Airlock Service Bus
> resources (`step_result`, `status_changed`, `scan_result`, `data_deletion`, `blob_created`) are
> **out of scope** — different producers/consumers, and a different replacement target (Storage
> Queues) makes more sense there.
>
> **Motivation:** message volume is under 100/day, ~1000/day at absolute peak. Service Bus
> Premium with private networking costs ~$7,000/year for that workload, and it's one more piece
> of infrastructure to operate. Postgres is already the standing state store since the
> Cosmos→Postgres migration (`docs/DB-README.md`), so it absorbs the queue instead of adding a
> third data platform.

**Supersedes:** the provisioning-queue half (Part 1) of
[`docs/AzureTRE/AZURETRE_SB_REPLACEMENT.md`](../AzureTRE/AZURETRE_SB_REPLACEMENT.md), which chose
Azure SQL for these same two queues. That doc was written 2026-06-08, before the Cosmos→Postgres
cutover landed, on the premise that "Postgres isn't otherwise in the stack, so don't add a second
store for the queue." That premise is now backwards — Postgres already is the stack. Part 2 of
that doc (Airlock → Storage Queues) is unaffected and still stands.

---

## Database Placement: new database, same server

A new database, `trequeue`, on the existing `azurerm_postgresql_flexible_server.pg` — not a new
server, not a schema inside the existing `opentre` database.

**Why a separate database rather than a schema in `opentre`:**

- The migration tooling already treats "another database on this server" as the normal case.
  `db/migrate-db.sh` loops over named databases — it already runs once against the `postgres`
  master database (just to create the API's role via `pgaadauth_create_principal_with_oid`) and
  once against `opentre` (the real schema). A third database drops into that same loop.
- **Tighter blast radius for a new consumer identity.** The Resource Processor has zero database
  access today. Giving its managed identity access to a `trequeue`-only role means it can never
  touch `opentre.resources` or any other state-store table, even by accident — whereas putting
  the queue in `opentre` would mean either widening RP's grant to the whole schema or fighting
  Postgres's per-schema (not per-table-group) grant model.
- **Different churn profile.** Queue rows are inserted, flipped to `processing`, then deleted or
  archived within minutes to hours — high write/delete turnover. The state-store tables are
  comparatively static. Separating them means autovacuum activity and table bloat on the queue
  tables never touches the tuning of the resource-state tables.
- No cost or networking difference either way — same server, same private endpoint
  (`shared_subnet_id`), same Entra-only auth model.

---

## Schema

One schema, `queue`, inside the new `trequeue` database. Two tables, mapping 1:1 onto the two
existing Service Bus queues:

```sql
-- 00001_extensions.sql
CREATE EXTENSION pgcrypto;   -- gen_random_uuid()
```

```sql
-- 00002_schema.sql
CREATE SCHEMA queue;

CREATE TABLE queue.deployment_requests (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    resource_id     uuid        NOT NULL,   -- session key: one worker per resource at a time
    operation_id    uuid        NOT NULL,   -- correlation id
    step_id         text        NOT NULL,
    action          text        NOT NULL,
    payload         jsonb       NOT NULL,
    status          text        NOT NULL DEFAULT 'pending'
                                 CHECK (status IN ('pending', 'processing', 'done', 'failed')),
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now()
);

-- claim predicate: cheap at this volume, no need for a covering index beyond this
CREATE INDEX ix_deployment_requests_pending
    ON queue.deployment_requests (created_at)
    WHERE status = 'pending';

CREATE INDEX ix_deployment_requests_processing
    ON queue.deployment_requests (resource_id)
    WHERE status = 'processing';

CREATE TABLE queue.deployment_statuses (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    operation_id    uuid        NOT NULL,   -- session key: preserves per-operation step ordering
    step_id         text        NOT NULL,
    resource_id     uuid        NOT NULL,
    status          text        NOT NULL,
    message         text,
    outputs         jsonb,
    consumed        boolean     NOT NULL DEFAULT false,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX ix_deployment_statuses_pending
    ON queue.deployment_statuses (created_at)
    WHERE consumed = false;

CREATE INDEX ix_deployment_statuses_locked
    ON queue.deployment_statuses (operation_id)
    WHERE consumed = false AND locked_by IS NOT NULL;
```

`status`/`consumed` use plain `text`/`boolean` with a `CHECK`, not a Postgres `ENUM` type —
matches how the rest of this codebase's Postgres schema avoids custom types, and avoids the
`ALTER TYPE ... ADD VALUE` friction if a status is ever added.

---

## Stored functions

The producer/consumer services never write raw SQL against these tables — they only call
functions. This isn't just convenience: every function is `SECURITY DEFINER`, so the API's and
Resource Processor's Postgres roles get **`EXECUTE` grants only, no table grants at all**. Neither
identity can run an ad-hoc `SELECT * FROM queue.deployment_requests` even if the application code
had a bug that tried to — the function surface *is* the entire permission surface.

### Signatures

| Function | Called by | Purpose |
|---|---|---|
| `queue.enqueue_deployment_request(p_resource_id uuid, p_operation_id uuid, p_step_id text, p_action text, p_payload jsonb) RETURNS uuid` | API | enqueue the next pipeline step for a resource |
| `queue.dequeue_deployment_request(p_lock_owner text, p_lock_duration interval DEFAULT interval '2 hours') RETURNS TABLE (...)` | Resource Processor | claim one job (0 or 1 rows) |
| `queue.complete_deployment_request(p_id uuid, p_succeeded boolean) RETURNS void` | Resource Processor | mark a claimed job done/failed, release the lock |
| `queue.cleanup_deployment_requests(p_older_than interval DEFAULT interval '30 days') RETURNS integer` | maintenance only | delete old done/failed rows |
| `queue.enqueue_deployment_status(p_operation_id uuid, p_step_id text, p_resource_id uuid, p_status text, p_message text, p_outputs jsonb DEFAULT NULL) RETURNS uuid` | Resource Processor | report a step's status back |
| `queue.dequeue_deployment_statuses(p_lock_owner text, p_limit integer DEFAULT 10, p_lock_duration interval DEFAULT interval '5 minutes') RETURNS TABLE (...)` | API | claim a batch of unconsumed status rows |
| `queue.complete_deployment_status(p_id uuid) RETURNS void` | API | mark a status row consumed after successful processing |
| `queue.requeue_deployment_status(p_id uuid) RETURNS void` | API | put the row back in the queue without consuming it — immediate retry (SB's "abandon" equivalent) |
| `queue.cleanup_deployment_statuses(p_older_than interval DEFAULT interval '30 days') RETURNS integer` | maintenance only | delete old consumed rows |

### Definitions

```sql
-- 00003_functions.sql

CREATE FUNCTION queue.enqueue_deployment_request(
    p_resource_id   uuid,
    p_operation_id  uuid,
    p_step_id       text,
    p_action        text,
    p_payload       jsonb
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
DECLARE
    v_id uuid;
BEGIN
    INSERT INTO queue.deployment_requests (resource_id, operation_id, step_id, action, payload)
    VALUES (p_resource_id, p_operation_id, p_step_id, p_action, p_payload)
    RETURNING id INTO v_id;

    PERFORM pg_notify('deployment_requests', p_resource_id::text);
    RETURN v_id;
END;
$$;

CREATE FUNCTION queue.dequeue_deployment_request(
    p_lock_owner    text,
    p_lock_duration interval DEFAULT interval '2 hours'
) RETURNS TABLE (
    id              uuid,
    resource_id     uuid,
    operation_id    uuid,
    step_id         text,
    action          text,
    payload         jsonb,
    status          text,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz,
    updated_at      timestamptz
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
BEGIN
    RETURN QUERY
    WITH candidate AS (
        SELECT id
        FROM queue.deployment_requests
        WHERE (status = 'pending' OR (status = 'processing' AND lock_expires_at <= now()))
          AND resource_id NOT IN (
              SELECT resource_id FROM queue.deployment_requests
              WHERE status = 'processing' AND lock_expires_at > now()
          )
        ORDER BY created_at
        LIMIT 1
        FOR UPDATE SKIP LOCKED
    )
    UPDATE queue.deployment_requests q
    SET status          = 'processing',
        locked_by       = p_lock_owner,
        lock_expires_at = now() + p_lock_duration,
        updated_at      = now()
    FROM candidate c
    WHERE q.id = c.id
    RETURNING
        q.id, q.resource_id, q.operation_id, q.step_id, q.action, q.payload,
        q.status, q.locked_by, q.lock_expires_at, q.created_at, q.updated_at;
END;
$$;

CREATE FUNCTION queue.complete_deployment_request(
    p_id        uuid,
    p_succeeded boolean
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
BEGIN
    UPDATE queue.deployment_requests
    SET status          = CASE WHEN p_succeeded THEN 'done' ELSE 'failed' END,
        locked_by       = NULL,
        lock_expires_at = NULL,
        updated_at      = now()
    WHERE id = p_id;
END;
$$;

CREATE FUNCTION queue.cleanup_deployment_requests(
    p_older_than interval DEFAULT interval '30 days'
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
DECLARE
    v_count integer;
BEGIN
    DELETE FROM queue.deployment_requests
    WHERE status IN ('done', 'failed')
      AND updated_at < now() - p_older_than;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

CREATE FUNCTION queue.enqueue_deployment_status(
    p_operation_id uuid,
    p_step_id      text,
    p_resource_id  uuid,
    p_status       text,
    p_message      text,
    p_outputs      jsonb DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
DECLARE
    v_id uuid;
BEGIN
    INSERT INTO queue.deployment_statuses (operation_id, step_id, resource_id, status, message, outputs)
    VALUES (p_operation_id, p_step_id, p_resource_id, p_status, p_message, p_outputs)
    RETURNING id INTO v_id;

    PERFORM pg_notify('deployment_statuses', p_operation_id::text);
    RETURN v_id;
END;
$$;

CREATE FUNCTION queue.dequeue_deployment_statuses(
    p_lock_owner    text,
    p_limit         integer  DEFAULT 10,
    p_lock_duration interval DEFAULT interval '5 minutes'
) RETURNS TABLE (
    id              uuid,
    operation_id    uuid,
    step_id         text,
    resource_id     uuid,
    status          text,
    message         text,
    outputs         jsonb,
    consumed        boolean,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz
)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
BEGIN
    RETURN QUERY
    WITH candidate AS (
        SELECT id
        FROM queue.deployment_statuses
        WHERE consumed = false
          AND operation_id NOT IN (
              SELECT operation_id FROM queue.deployment_statuses
              WHERE consumed = false AND locked_by IS NOT NULL AND lock_expires_at > now()
          )
        ORDER BY created_at
        LIMIT p_limit
        FOR UPDATE SKIP LOCKED
    )
    UPDATE queue.deployment_statuses q
    SET locked_by       = p_lock_owner,
        lock_expires_at = now() + p_lock_duration
    FROM candidate c
    WHERE q.id = c.id
    RETURNING
        q.id, q.operation_id, q.step_id, q.resource_id, q.status, q.message,
        q.outputs, q.consumed, q.locked_by, q.lock_expires_at, q.created_at;
END;
$$;

CREATE FUNCTION queue.complete_deployment_status(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
BEGIN
    UPDATE queue.deployment_statuses
    SET consumed = true, locked_by = NULL, lock_expires_at = NULL
    WHERE id = p_id;
END;
$$;

CREATE FUNCTION queue.requeue_deployment_status(p_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
BEGIN
    UPDATE queue.deployment_statuses
    SET locked_by = NULL, lock_expires_at = NULL
    WHERE id = p_id;
END;
$$;

CREATE FUNCTION queue.cleanup_deployment_statuses(
    p_older_than interval DEFAULT interval '30 days'
) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = queue AS $$
DECLARE
    v_count integer;
BEGIN
    DELETE FROM queue.deployment_statuses
    WHERE consumed = true
      AND created_at < now() - p_older_than;
    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;
```

`SET search_path = queue` on every function is deliberate, not decoration — a `SECURITY DEFINER`
function without a pinned `search_path` is a classic Postgres privilege-escalation hole (a caller
with `CREATE` on some schema earlier in their own `search_path` could shadow an unqualified name
the function relies on). Pinning it closes that off.

---

## Permissions

```sql
-- 00004_permissions.sql

GRANT CONNECT ON DATABASE trequeue TO "${API_PRINCIPAL_NAME}";
GRANT CONNECT ON DATABASE trequeue TO "${RP_PRINCIPAL_NAME}";

GRANT USAGE ON SCHEMA queue TO "${API_PRINCIPAL_NAME}";
GRANT USAGE ON SCHEMA queue TO "${RP_PRINCIPAL_NAME}";

-- API: producer of requests, consumer of statuses
GRANT EXECUTE ON FUNCTION queue.enqueue_deployment_request      TO "${API_PRINCIPAL_NAME}";
GRANT EXECUTE ON FUNCTION queue.dequeue_deployment_statuses     TO "${API_PRINCIPAL_NAME}";
GRANT EXECUTE ON FUNCTION queue.complete_deployment_status           TO "${API_PRINCIPAL_NAME}";
GRANT EXECUTE ON FUNCTION queue.requeue_deployment_status       TO "${API_PRINCIPAL_NAME}";

-- Resource Processor: consumer of requests, producer of statuses
GRANT EXECUTE ON FUNCTION queue.dequeue_deployment_request      TO "${RP_PRINCIPAL_NAME}";
GRANT EXECUTE ON FUNCTION queue.complete_deployment_request     TO "${RP_PRINCIPAL_NAME}";
GRANT EXECUTE ON FUNCTION queue.enqueue_deployment_status       TO "${RP_PRINCIPAL_NAME}";

-- migrate:down
```

Neither the `cleanup_*` functions nor any table-level privilege are granted to either runtime
role. Cleanup runs under the migrator/admin role, scheduled via `pg_cron` — `PG_CRON` is on the
`azure.extensions` allow-list (`core/terraform/postgres/locals.tf`), and two more server
parameters point it at this database specifically: `shared_preload_libraries = "pg_cron"` (static,
requires a restart — separate from the extensions allow-list, which only controls what
`CREATE EXTENSION` is permitted to install) and `cron.database_name = opentre_queue`, so pg_cron's
own scheduler and job table live in this database rather than the server's default. That means
the schedule calls (`00013_schedule_cleanup.sql`) can use plain `cron.schedule(job_name, schedule,
command)` rather than `cron.schedule_in_database(...)` — no cross-database targeting needed, since
the jobs' target database and pg_cron's home database are the same one:

```sql
-- 00013_schedule_cleanup.sql
SELECT cron.schedule('cleanup-deployment-requests', '0 3 * * *',
    'SELECT queue.cleanup_deployment_requests();');
SELECT cron.schedule('cleanup-deployment-statuses', '15 3 * * *',
    'SELECT queue.cleanup_deployment_statuses();');
```

`cron.schedule`'s named-job form upserts by job name, so replaying this migration is safe.

**`RP_PRINCIPAL_NAME`/`RP_PRINCIPAL_ID` are new** — the Resource Processor has no Postgres
identity today (`db/databases/postgres/00001_create_principal.sql` only creates the API's). It
needs the same treatment:

```sql
-- db/databases/postgres/00002_create_rp_principal.sql
SELECT pg_catalog.pgaadauth_create_principal_with_oid('${RP_PRINCIPAL_NAME}', '${RP_PRINCIPAL_ID}', 'service', false, false);
```

`migrate-db.sh` needs the VMSS managed identity's name/object id looked up the same way it
already does for the API (`az identity show ...`), and added to `_VARS_TO_RENDER` alongside
`API_PRINCIPAL_NAME`/`API_PRINCIPAL_ID`, plus a third `migrate_database` call:

```bash
log::h1 "Migrating database ${QUEUE_DB_NAME}"
migrate_database "${QUEUE_DB_NAME}" "${SCRIPT_DIR}/databases/trequeue" "${POSTGRES_FQDN}" "${POSTGRES_ADMIN_GROUP_NAME}"
```

---

## Ordering guarantees

The current SB `workspacequeue` uses sessions (`session_id = resource_id`) so exactly one worker
processes a given resource's steps at a time; `deploymentstatus` uses sessions on `operation_id`
for the same reason on the way back. The Postgres replacement reproduces both, but the mechanism
is subtler than "`FOR UPDATE SKIP LOCKED` handles it" — worth being precise:

- **`SKIP LOCKED` only prevents two workers claiming the *same row* concurrently** — it skips
  rows that are locked by another *uncommitted* transaction. The claiming transaction here
  commits immediately after flipping a row to `processing` (before Porter even starts), so a
  competing worker would **not** see a row lock on it moments later.
- **The `resource_id NOT IN (... processing ...)` predicate is what actually enforces the
  session guarantee** — it excludes every `pending` row whose `resource_id` already has a row
  sitting in `processing`, regardless of who committed that update or when. That's the real
  equivalent of "one session at a time per resource."
- If a Resource Processor worker crashes mid-job, the row is left sitting at `status =
  'processing'` forever unless the candidate selection itself also considers it. The outer
  `WHERE` clause is therefore `status = 'pending' OR (status = 'processing' AND lock_expires_at
  <= now())` — not just `status = 'pending'` — so an expired-lock row becomes claimable again by
  the same query that claims fresh ones. (An earlier draft of this filtered on `status =
  'pending'` alone; that silently orphaned crashed jobs, since a `processing` row never satisfies
  a `pending`-only filter no matter how far in the past its lock expired.) No separate reaper
  process needed; it falls out of the same `WHERE` clause on the next `dequeue_deployment_request`
  call.

One deliberate non-choice: **advisory locks** (`pg_advisory_lock`) were considered and rejected
for this. They only provide the guarantee for as long as the session holding them stays connected
— but a Porter run takes minutes, and the whole point of this design is to **not** hold a
database connection during that time (see below). An advisory lock would either have to be held
across the Porter run (defeating the purpose) or released before it starts (in which case it's
providing no protection during the window that actually matters). The row-state approach is
correct precisely because the "lock" is data, not a session property.

The Airlock SB queues (out of scope here) don't use sessions today — no per-request ordering
guarantee exists for them currently, so nothing is lost if they move to a best-effort FIFO
mechanism like Storage Queues later, per Part 2 of the older doc.

---

## LISTEN/NOTIFY

Each `enqueue_*` function calls `pg_notify` after inserting. Consumers `LISTEN` on a dedicated,
non-pooled connection and treat a notification purely as "something might be ready, poll now" —
`NOTIFY` is fire-and-forget (lost if no one is listening when it fires, 8000-byte payload cap), so
it's a latency optimization on top of the `SKIP LOCKED` poll, never a replacement for it. Pair it
with a fallback poll interval (a few seconds) so a dropped listener connection degrades to
"slightly slower," not "stuck." At this volume, the poll alone would already feel instant; NOTIFY
just avoids paying even that small delay on the common path.

---

## Not holding a connection during Porter runs

A Porter run takes minutes. The Resource Processor must not hold a pooled connection open for
that duration — it would exhaust the (deliberately small) pool and hold no useful lock anyway. The
shape is the same one already sketched for the (superseded) SQL Server version:

1. Acquire a short-lived connection → call `dequeue_deployment_request` → commit → release.
2. Run Porter with **no** database connection held.
3. Acquire a new short-lived connection → call `complete_deployment_request` (and, from within
   `invoke_porter_action`, `enqueue_deployment_status` for progress/outputs) → commit → release.

---

## Terraform

```hcl
# core/terraform/postgres/postgres.tf — new resource
resource "azurerm_postgresql_flexible_server_database" "queue_db" {
  name      = var.queue_db_name
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = local.postgres_charset
  collation = local.postgres_collation
}
```

- New variable `queue_db_name` (default `"trequeue"`) in `core/terraform/postgres/variables.tf`.
- `core/terraform/api-webapp/api-webapp.tf` — add `QUEUE_DB_NAME`, `POSTGRES_FQDN` (if not passed
  already) to the API app settings, alongside the existing `OPENTRE_DB_NAME`.
- `core/terraform/resource-processor/variables.tf` — add `queue_db_name`, `postgres_fqdn`,
  `managed_identity_client_id` to the VMSS environment variables. This is new plumbing for the
  Resource Processor — it has no Postgres-related settings today.
- No new private endpoint, DNS zone, or `azurerm_role_assignment` — Postgres Entra auth is a
  database-level role (via `pgaadauth_create_principal_with_oid`), not an ARM RBAC role, so
  there's nothing to wire up in `roles.tf` the way there would be for, say, Storage or Key Vault
  access.
- Once validated and cut over, delete `core/terraform/servicebus/service_bus.tf`'s
  `workspacequeue` and `service_bus_deployment_status_update_queue` resources. The namespace
  itself and the airlock SB resources stay until Part 2 (out of scope here) is also done.

---

## API / Resource Processor integration points

Same call sites identified for the (superseded) SQL Server version, now calling Postgres
functions instead of raw SQL:

| File | Change |
|---|---|
| `services/api/service_bus/helpers.py` | `send_deployment_message()` → `SELECT queue.enqueue_deployment_request($1,$2,$3,$4,$5)` |
| `services/api/service_bus/deployment_status_updater.py` | `receive_messages()` loop → `SELECT * FROM queue.dequeue_deployment_statuses($1)`, then `complete_deployment_status`/`requeue_deployment_status` per row instead of `complete_message`/`abandon_message` |
| `services/resource-processor/resource_processor.py` | `receive_message()` → `SELECT * FROM queue.dequeue_deployment_request($1)`; `send_status()` → `SELECT queue.enqueue_deployment_status(...)` |
| `services/resource-processor/libraries/config.py` | replace `service_bus_namespace`/`resource_request_queue`/`deployment_status_queue` fields with `postgres_fqdn`/`queue_db_name`/`managed_identity_client_id` |
| both `requirements.txt` | add `asyncpg`; remove `azure-servicebus` (once cutover is validated) |

Both services already authenticate to Azure via managed identity (API via
`core/credentials.py`, Resource Processor via `ManagedIdentityCredential` for Key Vault today), so
the Entra-token-as-password pattern is new plumbing but not a new concept for either. Token
refresh on the pool (Entra tokens expire ~24h) is the same open problem already flagged for the
API's own Postgres connection in `docs/database/api-cosmos-to-postgres-migration.md` — worth
solving once, shared by both.

---

## Rollout

1. Deploy the `trequeue` database, schema, functions, and both roles. Service Bus queues still
   exist and still carry traffic — no cutover yet.
2. Switch the API to call `enqueue_deployment_request` instead of sending to `workspacequeue`,
   and the Resource Processor to poll `dequeue_deployment_request` instead of the SB session
   receiver. Deploy both together (they must agree on transport).
3. Validate end-to-end (deploy/update/delete a workspace) for 24–48 hours.
4. Switch `deploymentstatus` the same way (Resource Processor → `enqueue_deployment_status`, API
   → `dequeue_deployment_statuses`).
5. Validate again, then remove `azurerm_servicebus_queue.workspacequeue` and
   `azurerm_servicebus_queue.service_bus_deployment_status_update_queue` from
   `core/terraform/servicebus/service_bus.tf`, and the `azure-servicebus` dependency from both
   services.

No data migration needed — both queues hold transient in-flight state only. Schedule the cutover
during a quiet period, or just let in-flight SB messages drain naturally before flipping the
producer side.
