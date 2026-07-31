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

> **Note:** §2/option 1 above is the *simplest* path, but it makes the runtime API a full DB admin. The addendum below works through how to avoid that while keeping deployment fully automated.

---

# Addendum — Least-privilege provisioning without giving the API admin

> Added 2026-07-13. Expands on the deployment/identity question: how to grant the API only the access it needs, keep the runtime API off any admin role, and still automate everything into the build — including future schema migrations.

## How OpenTRE already reaches private data planes at deploy time

Grounding first, because it decides where a privileged migration step can run. From [`core/deploy-core.sh`](../../core/deploy-core.sh):

- Terraform/tofu applies from the **deploy agent (devcontainer/CI), not from inside the VNet**. It reaches private resources by *temporarily poking a firewall hole* for its own public IP — `sa::add_network_exception`, `kv::add_network_exception` — then removing it. The mgmt storage account and core Key Vault are **public-with-firewall**, not private-endpoint-only.

That idiom is the key to keeping the API non-admin, because it tells you *where a privileged migration step can run*.

## The one unavoidable truth

With local auth disabled, **creating an Entra-mapped Postgres role and granting it privileges is a data-plane operation** (`SELECT pgaadauth_create_principal(...)` + `GRANT`). ARM/Terraform can't do it. So *something* must connect to the DB as an Entra admin at deploy time.

The goal isn't to eliminate that privileged actor — it's to make it a **deploy-time job with a separate identity**, so the **running API is never that actor**. Two identities:

| Identity | Privilege | When it connects | Lives where |
|---|---|---|---|
| **Migrator** | Entra admin (member of an Entra admin *group*) | Deploy time only, one-shot | A CI/deploy job or in-VNet container |
| **API runtime** | Least-privilege role (see below) | Continuously | App Service MI |

Make an **Entra security group** the server's AAD admin (control-plane, via `azurerm_postgresql_flexible_server_active_directory_administrator`), and put the *migrator* managed identity in that group. No humans, no passwords — fully automated, and the admin is a deploy-time identity, not the API.

## What privilege the API runtime role actually gets

Two sensible tiers — pick based on **who you want to run schema migrations**:

**Tier A — DML-only (most locked down).** The API can `SELECT/INSERT/UPDATE/DELETE` on the app tables and nothing else. No DDL, no admin. Every schema change *must* go through the migrator job. Strongest posture; recommended given the goal of not privileging the API.

```sql
-- run by the migrator, as admin
SELECT pgaadauth_create_principal('id-api-<treid>', false, false);  -- maps the API's MI, not admin, not replication
GRANT CONNECT ON DATABASE azuretre TO "id-api-<treid>";
GRANT USAGE ON SCHEMA tre TO "id-api-<treid>";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA tre TO "id-api-<treid>";
-- so future migrator-created tables are auto-granted, no re-grant per migration:
ALTER DEFAULT PRIVILEGES IN SCHEMA tre GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO "id-api-<treid>";
```

The `ALTER DEFAULT PRIVILEGES` line is what makes Tier A comfortable long-term: when the migrator later creates a new table in a migration, the runtime role automatically gets DML on it — no coupling between migrations and grants.

**Tier B — schema-owner (middle ground).** The API owns a dedicated schema `tre` and can run DDL *within it* (so the API image itself can run migrations at startup), but it is **not a server admin** — it can't touch other databases/schemas, roles, or server config. A legitimate "own your own schema" posture that avoids a separate migration job entirely; blast radius is one schema. Choose this only if you'd rather migrations ship with the API than run as a separate step.

Recommendation: **Tier A**, because it keeps the API entirely off DDL, and Alembic-under-the-migrator (below) gives clean migrations anyway.

## Where the migrator job runs — the real decision

Coupled to the DB's network posture. Three automatable options:

### Option 1 — Public-with-firewall + temporary exception (matches OpenTRE's existing idiom) ⭐

Deploy Postgres with public access + `azurerm_postgresql_flexible_server_firewall_rule`, defaulting to deny. In `deploy-core.sh`, do exactly what the KV/storage steps already do: temporarily allow the deploy agent's IP, run the provisioning + migrations from the deploy agent (as the migrator identity, token auth), then remove the rule.

- **Pros:** zero in-VNet compute; reuses the exact pattern already in the codebase; the Terraform `cyrilgdn/postgresql` provider can manage the runtime role + grants *declaratively as code* from the agent.
- **Cons:** the DB has a public endpoint (firewalled) — a slight reduction from Cosmos's private-endpoint-only posture, but **consistent with how the core KV and mgmt storage account already work here**, so it's within the existing threat model rather than a new hole.

### Option 2 — Private-endpoint-only + one-shot in-VNet job

Keep the DB private (no public endpoint, matching Cosmos today). Run the migrator *inside the VNet*:

- **`azurerm_resource_deployment_script_azure_cli`** with `subnetIds` (deployment scripts support private networking) — a managed, ephemeral container Terraform spins up, runs the bootstrap SQL + Alembic, then tears down. Cleanest "in-VNet, fully automated, no standing compute" answer.
- or an **`azurerm_container_group` (ACI)** in a delegated subnet — same idea, more manual lifecycle.

- **Pros:** DB stays fully private; strongest network posture.
- **Cons:** new moving part; the deployment-script/ACI needs the delegated subnet + the migrator MI; slightly more to debug.

### Option 3 — Piggyback the resource-processor VMSS

The RP is already in the VNet with a managed identity, so it *could* run migrations. **Avoid it** — it couples DB schema lifecycle to the RP and muddies responsibilities. Listed only for completeness.

## Ongoing schema migrations

Introduce **Alembic** in the API image, but **run it as the migrator, never the runtime API**:

- The migrator connects (via Option 1 or 2) and runs `alembic upgrade head`. Alembic's version table makes it idempotent and re-runnable on every deploy.
- Because the runtime role has `ALTER DEFAULT PRIVILEGES` set (Tier A), new tables from migrations are automatically usable by the API with no extra grant step.
- The runtime API keeps DML-only forever. Schema evolution flows exclusively through the migrator channel built for bootstrap.

This satisfies "may need schema migrations down the line" without ever escalating the API.

## Addendum recommendation

1. **Two identities:** migrator (member of an Entra admin *group* that is the PG AAD admin) + API runtime (Tier A, DML-only).
2. **Where it runs:** start with **Option 1** (public-with-firewall + temporary exception) because it mirrors the KV/storage pattern already in `deploy-core.sh` and needs no new in-VNet compute. If keeping the DB private-endpoint-only is a hard requirement, use **Option 2** (`azurerm_resource_deployment_script_azure_cli` in a delegated subnet).
3. **Migrations:** Alembic, executed by the migrator on every deploy; `ALTER DEFAULT PRIVILEGES` keeps the runtime role zero-touch.

Net: the API is never a server admin and never even has DDL — it only ever gets DML on the `tre` schema.

---

# Appendix — Tooling reference

Two pieces of tooling referenced above, explained for anyone new to them.

## `azurerm_resource_deployment_script_azure_cli`

The Terraform wrapper around an Azure feature called **Deployment Scripts** (`Microsoft.Resources/deploymentScripts`). It runs an arbitrary shell/CLI script *as part of a deployment*, on Azure-managed throwaway compute, instead of only declaring resources.

Under the hood:

- On apply, Azure spins up a **transient Azure Container Instance** (the `azure-cli` image) plus a **storage account** (for the script, logs, and outputs).
- The script runs there — you can `az ...`, `psql ...`, or run a Python migration.
- It runs under a **managed identity you assign**, so the script is already authenticated as that identity — this is how the "migrator" identity connects to Postgres.
- `stdout` / a `$AZ_SCRIPTS_OUTPUT_PATH` file can be captured back into Terraform as `outputs`.
- Afterwards the ACI + storage are **cleaned up** (per a retention setting). Ephemeral by design — nothing keeps running.
- It can be attached to a **subnet** (`subnetIds`), which is why it fits Option 2: it runs *inside the VNet*, reaches a private-endpoint-only Postgres, then disappears.

In one line: "Terraform, run this one-shot script on disposable in-network compute as this identity, and hand me the output." There's also a PowerShell variant (`azurerm_resource_deployment_script_azure_power_shell`). Caveats: it's a bit of a black box to debug (logs land in the storage account), and container cold-start adds a couple of minutes to `apply`.

## Alembic (and how it compares to Flyway)

**Alembic** is the schema-migration tool from the SQLAlchemy project — the de-facto standard for migrations in Python apps, which is why it fits here (the API is Python/FastAPI). Conceptually it's **Flyway-for-Python**:

| | Alembic | Flyway |
|---|---|---|
| Ecosystem | Python (SQLAlchemy) | JVM (but DB-agnostic CLI) |
| Version tracking | `alembic_version` table in the DB | `flyway_schema_history` table |
| Command | `alembic upgrade head` | `flyway migrate` |
| Migration format | **Python files** with `upgrade()` / `downgrade()` | Primarily **plain `.sql`** files (`V1__…sql`); Java optional |
| Ordering | Revision graph (each migration points at its parent) | Linear version numbers (`V1`, `V2`, …) |
| Rollback | First-class `downgrade()` in every migration | Undo migrations are a paid/Teams feature |
| Autogenerate | Can **diff models against the DB** and draft a migration | No model diffing (not tied to an ORM) |

Same mental model as Flyway: an ordered set of migrations, a version table so each runs exactly once, and `upgrade head` is idempotent and safe on every deploy. Practical differences:

- Migrations are **Python**, not SQL files — a plus here (you can write data-backfill logic, conditionals), a minor con if you prefer pure SQL.
- **Revision graph vs linear versions** — Alembic handles branching/merging histories more explicitly, which matters when migrations are authored in parallel.
- **Autogenerate** only helps if you define SQLAlchemy models. In the JSONB-document design the schema is tiny (a few `id/data/etag` tables), so you'd likely hand-write the few migrations rather than rely on autogenerate.

Either tool works. Alembic is suggested purely because it's the same language/runtime as the API, so it ships in the same container image with no extra toolchain. If you'd rather keep migrations as plain versioned `.sql` and are comfortable adding a non-Python tool to the deploy, **Flyway is an equally valid choice** — the migrator-identity / where-it-runs design above doesn't change either way.

---

# Addendum 2 — Identity model & Entra rights

> Added 2026-07-13. Works through exactly which identities are involved at each stage, which already exist, which are new, and which require Entra (Microsoft Graph / directory) permissions vs. only control-plane (ARM) rights. Chosen deployment shape for this addendum: **public-with-firewall + temporary firewall exception**, migrations run by a **separate `migrate-db.sh`** script (not Terraform), using **Flyway**.

## Convention that drives everything

The core Terraform **does not use the `azuread` provider**. Every Entra object (app registrations, service principals) is created by CLI scripts in [`common/scripts/entra/`](../../common/scripts/entra/), run by an Entra-privileged admin *before* Terraform, with the resulting IDs fed into TF as config vars. New Entra objects should follow that same pattern — created in an `entra-*` script, not in core TF — so the core deploy principal never needs Entra-write privileges.

## The three questions

**1. Does the deployment identity running the migration need Entra (directory) rights?**
**No.** It needs three things, none of which are Graph permissions:
- to be **designated the server's Entra admin** — a *control-plane* assignment in TF (`azurerm_postgresql_flexible_server_active_directory_administrator`), not a Graph permission;
- **network access** — the temporary firewall rule;
- a **DB access token** — `az account get-access-token --resource https://ossrdbms-aad.database.windows.net`, which any Entra identity can request with no special rights.

The one thing that *would* pull in Graph is creating the API's role **by display name** (`pgaadauth_create_principal`), which triggers a name→objectId lookup. Avoid it by creating **by object id** (`pgaadauth_create_principal_with_oid`) — the API MI's object id is already known from TF. The migrator stays Graph-free.

**2. Can the admin group be created in Terraform alongside the DB?**
Technically yes (`azuread_group`), but **don't** do it in core TF: it breaks the "no Entra objects in core TF" convention, and creating a group forces the *core deploy principal* to hold `Group.ReadWrite.All` / Groups Administrator — an Entra-write privilege it deliberately doesn't need. Instead create the group in a small `entra-*` script (run by an Entra admin), pass its object id to TF as config, same lifecycle as the app registrations.

**3. Does the DB need an Entra identity at runtime to validate logins?**
**Yes — the analog of the Azure SQL "Directory Readers" requirement.** Flexible Server requires a **user-assigned managed identity attached to the server** for Entra auth to function. Whether that *server identity* also needs Microsoft Graph directory-read permissions depends on login style:
- **Individual (OID) principals** → validated by OID, group membership not consulted → **minimal/no Graph needed**.
- **Group-based** logins/admin → the server must query Graph to validate membership → the server identity needs Graph app-roles (`User.Read.All`, `GroupMember.Read.All`, `Application.Read.All`), and granting those is itself a *privileged* Entra-write action (Privileged Role Administrator), so it belongs in an entra script.

> Verify against current Azure docs / test in-tenant: the exact Graph permission set the server identity needs, and whether the individual-OID path truly needs none. This is the one item with residual uncertainty.

## Identity map by stage

| Stage | Acts as | Identity | New? | Needs Entra-directory rights? |
|---|---|---|---|---|
| **Provision** (terraform apply) | Deploying principal | `az login` / CI SP | existing | No — control-plane only (Contributor) |
| — creates server identity | — | **`id-postgres-<treid>` (server MI)** | **NEW (TF)** | Only if group logins used |
| — sets AAD admin | — | deployer *or* admin group | group is NEW (script) | Group creation needs Entra-write (script, not core TF) |
| **Migrate** (`migrate-db.sh`) | Deploying principal = AAD admin | `az login` / CI SP | existing | **No** (creates API role by OID) |
| **Runtime** (API→DB login) | API managed identity | **`id-api-<treid>`** | existing (reused) | No |
| — server validates that login | Server MI | `id-postgres-<treid>` | NEW | Only for group membership validation |

**Inventory:**
- **Already have:** the API MI (`api_identity` in [`api-webapp/identity.tf`](../../core/terraform/api-webapp/identity.tf)) → reused for runtime DB login; the deploying principal → reused as migration admin. (The resource-processor MI is irrelevant — RP doesn't touch the DB.)
- **Must create:** one **server managed identity** (`id-postgres-<treid>`, in TF). Optionally an **Entra admin group** (in an entra script, not core TF).
- **Requires Entra rights:** only on the group path — group creation and the server-MI Graph grant, both via scripts run by an Entra admin. The individual-principal path needs **zero** new Entra-write privileges.

## The decision: individual vs group admin

| | Path A — all individual principals | Path B — group-based admin |
|---|---|---|
| Admin | deploying principal (whoever runs deploy) | Entra group (multi-admin, rotation-friendly) |
| Server MI Graph rights | none/minimal | required (privileged grant) |
| New Entra-write privileges at setup | **none** | group create + Graph app-role grant |
| Entra script needed | no | yes (create group, grant server MI) |
| Ops nicety | admin = deployer-of-record only | several named admins |

Both paths create the **API** role identically (individual, by OID) — the choice is only about the *admin*. Path A is least-privilege with the fewest moving parts and needs no Entra-write at all; Path B is nicer operationally but pulls Graph/privileged-Entra setup into a script. You can **start with A and add the group later** — switching the admin is a one-line TF change plus the script.

**Recommendation:** given how deliberately the codebase keeps Entra-write out of the core deploy path, **Path A now**, group later if named multi-admin is wanted.
