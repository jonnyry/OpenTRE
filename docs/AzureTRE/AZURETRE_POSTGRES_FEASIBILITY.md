# Replacing Cosmos DB with Azure Database for PostgreSQL — Feasibility & Complexity

> Written 2026-07-13. Based on a walk-through of the current OpenTRE codebase (`services/api`, `services/resource-processor`, `core/terraform`).
>
> Focus: feasibility and complexity of swapping Cosmos DB (SQL API) for **Azure Database for PostgreSQL Flexible Server**, with emphasis on **Entra-only auth (local auth disabled)**, **deployment/data-plane provisioning**, networking, permissions, and the **API migration**.
>
> A broader, earlier plan that also covers Service Bus replacement lives in [`AZURETRE_COSMOS_REPLACEMENT.md`](./AZURETRE_COSMOS_REPLACEMENT.md). This document is the narrower, auth-and-deployment-focused view.

---

## Summary verdict

Replacing Cosmos with PostgreSQL Flexible Server is **very feasible and moderate in complexity**. Why it's easier than it first appears:

- **Only one component touches the database** — the API app ([`services/api`](../../services/api)). The resource-processor talks purely over Service Bus ([`resource_processor.py`](../../services/resource-processor/resource_processor.py)), and the deployment-status updater runs *inside* the API process reusing the same repositories. Single code surface to migrate.
- **Cosmos is used as a plain document store**, not relationally. Every query is a cross-partition `SELECT * FROM c WHERE …` with equality, `!=`, `CONTAINS`, `ORDER BY`, `TOP 1`. No JOINs, stored procedures, UDFs, or triggers. Maps almost mechanically onto Postgres **JSONB**.
- All DB access funnels through **one ~65-line base class** ([`db/repositories/base.py`](../../services/api/db/repositories/base.py)) plus ~15 query strings across the repositories.

The genuinely tricky parts are (1) the **etag optimistic-concurrency** semantics and (2) **granting the API's managed identity data-plane access when local auth is disabled** — because, unlike Cosmos, Postgres cannot do that through ARM/Terraform.

**Rough sizing:** ~1–2 weeks for one engineer to migrate the API with tests green, plus a few days for Terraform / networking / auth.

---

## 1. How Cosmos does auth & permissions today

This is the crux of the deployment question, so worth making explicit. Cosmos has a **control-plane-exposed data-plane RBAC** model. In [`cosmos.tf`](../../core/terraform/cosmos/cosmos.tf) local auth is already disabled (`local_authentication_enabled = false`), and the API's managed identity is granted data access entirely through **ARM/Terraform**:

- [`api-webapp/identity.tf`](../../core/terraform/api-webapp/identity.tf) — `azurerm_cosmosdb_sql_role_assignment` assigns the built-in **Cosmos DB Data Contributor** role (`00000000-0000-0000-0000-000000000002`) to the API's managed identity.
- The app then connects with `DefaultAzureCredential` and no key ([`api/dependencies/database.py`](../../services/api/api/dependencies/database.py)).
- Containers are even created through the **management plane** (`CosmosDBManagementClient`) at startup ([`db/events.py`](../../services/api/db/events.py)), not via data-plane SQL.

So today **everything — schema and permissions — is done through ARM**. No in-network data-plane connection is needed. That is exactly what changes with Postgres.

---

## 2. The Postgres deployment story — the hardest part

With Postgres Flexible Server + Entra auth + local auth disabled, responsibilities split across two planes:

| Task | Cosmos (today) | Postgres |
|---|---|---|
| Create server/DB | ARM | ARM (`azurerm_postgresql_flexible_server`) |
| Set Entra admin | n/a | ARM (`azurerm_postgresql_flexible_server_active_directory_administrator`) |
| **Grant API identity DB access** | **ARM** (role assignment) | **Data-plane SQL** — must connect on :5432 |
| Create schema | ARM (mgmt client) | **Data-plane SQL** (`CREATE TABLE`) |

The problem: with `public_network_access` disabled and the server private, creating a Postgres role for the managed identity (`SELECT pgaadauth_create_principal(...)` from the `pgaadauth` extension) requires a **network path to the DB from something authenticated as the Entra admin**. Terraform's `azurerm` provider cannot do it. Options, best-first:

1. **Make the API's managed identity (or an Entra group it belongs to) the server's Entra admin, via ARM only.** Admins authenticate without any data-plane user-provisioning step. Sidesteps the bootstrap-connection problem entirely — pure Terraform, mirrors today's "all through ARM" model. Trade-off: the API identity is a full DB admin (acceptable for a single-tenant state store holding only TRE control data). **Recommended.**

2. **Data-plane bootstrap job inside the VNet.** A short-lived container/script (Azure Container Instance in the delegated subnet, or a step on the resource-processor VMSS) connects as the Entra admin and runs `pgaadauth_create_principal` + `GRANT`. More moving parts; needs an admin credential at deploy time.

3. **Terraform `cyrilgdn/postgresql` provider** to manage roles/grants as code — but it needs line-of-sight to the private server from wherever `terraform apply` runs, so the deploy agent must be VNet-joined.

With **option 1**, schema creation (`CREATE TABLE IF NOT EXISTS`) then happens from the API itself at startup — a direct analog of the existing `create_container_if_not_exists` in [`db/events.py`](../../services/api/db/events.py).

---

## 3. Networking

Low complexity — a like-for-like swap of the private endpoint already in [`cosmos.tf`](../../core/terraform/cosmos/cosmos.tf):

- Cosmos uses a **private endpoint** into `shared_subnet`. Postgres Flexible Server (VNet-integrated mode) instead wants a **delegated subnet** (`Microsoft.DBforPostgreSQL/flexibleServers`) + the `privatelink.postgres.database.azure.com` private DNS zone. Either add a small delegated subnet or use the private-endpoint variant of Flexible Server.
- Update the network module to add the new DNS zone (replacing `cosmos_dns_zone_id`).
- Keep `public_network_access_enabled = false`.

---

## 4. Authentication (Entra, local auth disabled)

- Server-side: set `authentication { active_directory_auth_enabled = true, password_auth_enabled = false }` on the Flexible Server, plus the Entra admin (see §2, option 1).
- App-side: replace the `CosmosClient` in [`database.py`](../../services/api/api/dependencies/database.py) with an `asyncpg`/`psycopg` pool where the **password is an Entra access token** obtained from `DefaultAzureCredential` for scope `https://ossrdbms-aad.database.windows.net/.default`. Tokens expire (~24h) — refresh on expiry / pool re-auth.
- The `STATE_STORE_KEY` / `STATE_STORE_SSL_VERIFY` local-emulator key path goes away; SSL is required against the managed server.

---

## 5. API migration — the concrete work

Because Cosmos is used as a document store, the cleanest path is to **keep documents as JSONB** and rewrite only the data layer. Domain models ([`models/domain/resource.py`](../../services/api/models/domain/resource.py) etc.) stay almost identical.

**Schema:** one table per container, e.g.

```sql
CREATE TABLE resources (id TEXT PRIMARY KEY, data JSONB NOT NULL, etag TEXT NOT NULL);
```

(`ResourceHistory` keyed on `resourceId` instead of `id`.)

**What changes:**

| File / area | Effort | Notes |
|---|---|---|
| [`db/repositories/base.py`](../../services/api/db/repositories/base.py) | **Medium** | Rewrite all 8 methods against `asyncpg`/`psycopg`. `read_item_by_id` → `WHERE id=$1`; `save_item`/`upsert` → `INSERT … ON CONFLICT`; `query` → run translated SQL. |
| [`api/dependencies/database.py`](../../services/api/api/dependencies/database.py) | Medium | Replace `CosmosClient` singleton with an asyncpg pool using `DefaultAzureCredential` token as password (refresh on expiry). |
| ~15 query strings across repos | **Medium (mechanical)** | Translate `SELECT * FROM c WHERE c.resourceType=@x` → `SELECT data FROM t WHERE data->>'resourceType'=$1`. The dynamic builders in [`airlock_requests.py`](../../services/api/db/repositories/airlock_requests.py), [`operations.py`](../../services/api/db/repositories/operations.py), and the `CONTAINS`/`TOP 1`/`VALUE` cases in [`resources.py`](../../services/api/db/repositories/resources.py) need individual attention but are small. |
| **etag concurrency** | **Medium–High** | Cosmos auto-manages `_etag` + `MatchConditions.IfNotModified` in [`base.py`](../../services/api/db/repositories/base.py). Replicate with an `etag` column set to a new UUID on every write, and `UPDATE … WHERE id=$1 AND etag=$2` — if `rowcount==0`, raise a `PreconditionFailed`. Then map the ~7 `CosmosAccessConditionFailedError` catch sites (in [`workspaces.py`](../../services/api/api/routes/workspaces.py), [`shared_services.py`](../../services/api/api/routes/shared_services.py), [`service_bus/helpers.py`](../../services/api/service_bus/helpers.py)) to that new exception. The `_etag`-unescaping validators in the models can be dropped. |
| Exception mapping | Low | `CosmosResourceNotFoundError` → the existing `EntityDoesNotExist` at the ~3 raise sites. |
| [`db/events.py`](../../services/api/db/events.py) | Low | Replace mgmt-client container creation with `CREATE TABLE IF NOT EXISTS` (or introduce Alembic). |
| [`services/health_checker.py`](../../services/api/services/health_checker.py) | Low | `SELECT 1`. |
| [`core/config.py`](../../services/api/core/config.py) | Low | Swap `STATE_STORE_*` / `COSMOSDB_*` for PG connection settings. |
| Tests | Medium | `tests_ma/test_db/*` mock the Cosmos container proxy; they'd need reworking for the new base repo. |
| Local dev | Low | [`.env.sample`](../../services/api/.env.sample) + swap the Cosmos emulator for a `postgres` container. Arguably *easier* than the Cosmos emulator. |

---

## 6. Data migration

If there are existing deployments, a one-off export of the 5 containers to the new tables (each Cosmos doc → one JSONB row). Trivial for greenfield; a small script for existing ones. No live-data-in-transit concern since the API is the only reader/writer and can be stopped during cutover.

---

## Recommendation

A clean, well-bounded migration precisely because Cosmos is used as a schemaless document store with a single consumer. Keep the JSONB-document approach to minimize churn. The real design decisions are two:

1. **etag concurrency** → self-managed `etag` column + rowcount check.
2. **Identity/deploy** → make the API's managed identity (or its Entra group) the Postgres **Entra admin via ARM**, so deployment stays control-plane-only and you never need an in-VNet data-plane provisioning step. This is the direct answer to the "you need a data-plane connection to add users" concern: normally yes, but this admin model lets you avoid it.
