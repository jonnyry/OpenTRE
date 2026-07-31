# Migrating the API from Cosmos DB to PostgreSQL — current-state assessment

Assessment of what remains to port `services/api` from Cosmos DB to the PostgreSQL Flexible
Server now deployed in `core/terraform/postgres/` and patched by `db/`. Written against a
snapshot where Postgres exists in parallel with Cosmos and the API still reads/writes Cosmos.

## Docs review

- [`docs/DB-README.md`](DB-README.md) and
  [`docs/AzureTRE/AZURETRE_POSTGRES_FEASIBILITY.md`](AzureTRE/AZURETRE_POSTGRES_FEASIBILITY.md)
  lay out the plan: JSONB document-store shape (`id`/`data`/`etag` per table), one table per
  Cosmos container, `opentre` schema, DML-only runtime role, migrator-identity model. What's
  actually built (`core/terraform/postgres/`, `db/databases/`) matches that plan closely —
  Entra-only auth, public-with-firewall + temporary exception
  (`common/libraries/az-pg-add-network-exception.sh`), Tier-A DML grants in
  `db/databases/opentre/00003_permissions.sql`, API role created by object-id in
  `db/databases/postgres/00001_create_principal.sql` (Graph-free). No drift between the docs
  and what's built.
- [`docs/options-for-database-patching.md`](options-for-database-patching.md) — option 3
  ("patch as part of standard deployment run, open Postgres firewall to runner IP") is the one
  that got implemented.
- Deployment ordering confirmed from `.github/workflows/deploy.yml` and the `Makefile`: both run
  `deploy-core.sh` (terraform apply — restarts the API with new image/settings) **then**
  `migrate-db.sh` (creates the API's Postgres role via `pgaadauth_create_principal_with_oid`,
  then patches the `opentre` schema) as a separate later step. So there's a real window where
  the API container is up, pointed at Postgres, but **neither the API's DB role nor the schema
  exist yet.** This is what drives the resilient-startup requirement below.

## Cosmos usage inventory (`services/api`)

Everything funnels through one place, confirming the feasibility doc's "single ~65-line base
class" claim:

- **`db/repositories/base.py`** — 8 methods, all Cosmos SDK calls (`query_items`, `read_item`,
  `create_item`, `upsert_item`, `replace_item` w/ `MatchConditions.IfNotModified`,
  `delete_item`). Every repo goes through this.
- **8 repo files** (~15 query shapes total) — mostly parameterized `SELECT * FROM c WHERE ...`,
  plus a few Cosmos-specific constructs: `TOP 1` (`resources.py`), `CONTAINS()` (`resources.py`
  dependency-list search — the Postgres schema already has the `pg_trgm` GIN index for this, so
  `db/databases/opentre/00002_schema.sql` anticipated it), `VALUE` scalar projection
  (`resource_templates.py`), and dynamic `ORDER BY c.<field>`.
- **`db/repositories/operations.py`** is the outlier — its 4 queries build SQL via raw f-string
  interpolation rather than `@param` binding. Not exploitable today (values are internal/enum),
  but it must become parameterized (`$1`) in the rewrite, not copy-pasted.
- **`db/events.py`** — `bootstrap_database()` currently creates Cosmos containers via the
  **management-plane** SDK (`CosmosDBManagementClient`) at every API startup. This entire
  function needs to disappear/change meaning — schema creation moves to the migrator (dbmate),
  never the API.
- **Etag concurrency** — ~7 catch sites for `CosmosAccessConditionFailedError`
  (`api/routes/workspaces.py` ×4, `shared_services.py`, `service_bus/helpers.py`'s
  retry-on-conflict logic), plus `CosmosResourceNotFoundError` → `EntityDoesNotExist` in 2
  repos, plus quote-stripping etag validators in `models/domain/resource.py` and
  `airlock_request.py` (Cosmos escapes etags as a quoted string; Postgres's plain UUID text
  won't need that).
- **`services/health_checker.py`** — sole state-store health probe, Cosmos-specific exception
  types.
- **`core/config.py`** — `STATE_STORE_*`/`COSMOSDB_*` vars, plus 5 hardcoded container-name
  constants that map 1:1 onto the 5 tables.
- **Tests** — ~2340 lines across `tests_ma/test_db/`, but the coupling to the actual Cosmos SDK
  surface is shallow — most tests mock the *repository's own methods*
  (`repo.query = AsyncMock(...)`), not Cosmos objects directly. Only `conftest.py`'s shared
  fixture, `test_base_repository.py`, and `test_events.py` touch the Cosmos SDK surface
  directly. `test_events.py` needs a full rewrite; the rest mostly survive.
- No Postgres driver in `requirements.txt` yet (`asyncpg` or `psycopg` needs adding);
  `.env.sample` still only documents Cosmos vars.

Nothing here changes the feasibility doc's verdict — it's a clean, well-bounded rewrite.

## The resilient-startup design

This is the piece that doesn't exist yet in the earlier docs and needs designing, driven by the
deploy-ordering gap above:

1. **Replace `db/events.py`'s `bootstrap_database()`** — instead of creating containers, it
   becomes a **readiness check**: try to open a connection to the `opentre` database using an
   Entra access token (scope `https://ossrdbms-aad.database.windows.net/.default`) as the
   password, via `get_credential_async()` (already reusable from `core/credentials.py`).
2. **Classify failures into "not ready yet, keep waiting" vs. real errors:**
   - Auth/role failure (the API's Postgres role doesn't exist yet — happens before
     `migrate-db.sh`'s `00001_create_principal.sql` runs) → treat as not-ready, back off.
   - `schema_migrations` relation doesn't exist yet (dbmate hasn't run at all) → not-ready,
     back off.
   - Connects fine, but `SELECT version FROM public.schema_migrations ORDER BY version DESC
     LIMIT 1` is behind the expected version → not-ready, back off.
   - Only return "ready" once connected **and** at/past the expected version.
3. **The "latest schema version" var** — add e.g. `REQUIRED_SCHEMA_VERSION = "00003"` to
   `core/config.py` for now (matches dbmate's version string format, zero-padded so lexical
   `ORDER BY`/comparison is safe). This should become a real deploy-time parameter later; a
   hardcoded constant is the right stopgap for now.
4. **Reuse the existing retry shape** — `main.py`'s lifespan already does
   `while not await bootstrap_database(): await asyncio.sleep(5)`; that loop structure carries
   over unchanged, just with the new check function underneath. Worth considering a backoff cap
   and an escalated log level after N attempts so a truly stuck deploy is visible in App
   Insights rather than looping silently forever.

## Snags / things to decide before implementing

- **Token refresh on the connection pool.** Entra tokens for Postgres expire (~24h). `asyncpg`
  supports passing an async callable as `password=`, invoked per new physical connection —
  that's the clean fix (new pool connections always get a fresh token; existing sessions don't
  need mid-session reauth). Needs a small token-cache-with-refresh wrapper around
  `get_credential_async()`, not just a one-shot token fetch.
- **`operations.py`'s string-interpolated queries** — must be parameterized properly during the
  rewrite, not ported as-is.
- **Dynamic `ORDER BY c.<field>`** (`airlock_requests.py`) — Postgres can't parameterize a
  column/JSON-key name via `$1`. Needs an explicit allow-list of sortable fields validated
  before being spliced into the SQL text, since it's now hand-built SQL rather than Cosmos's
  parameter API.
- **Etag write semantics** — the `opentre.resources` etag column has
  `DEFAULT gen_random_uuid()::text`, but Postgres defaults only fire on `INSERT`, not `UPDATE`.
  Every update path must explicitly `SET etag = gen_random_uuid()::text ... WHERE id=$1 AND
  etag=$2` and treat `rowcount=0` as the precondition failure — easy to miss since the default
  makes it *look* automatic.
  - Considered a `BEFORE UPDATE` trigger instead (`NEW.etag := gen_random_uuid()::text`),
    which would be a closer match to Cosmos's actual guarantee (etag bump enforced at the
    storage layer, not something the caller has to remember) and would catch any future write
    path that bypasses `base.py`. **Decision: keep it explicit in application code for now** —
    this codebase doesn't use stored procedures/triggers yet (`docs/TODO.md` lists "Add stored
    procedures" as unimplemented backlog), and since every repo already funnels writes through
    the same one or two methods in `base.py`, the explicit approach's "forget it somewhere"
    risk is low today. Revisit as a trigger once/if the DB layer moves to stored procedures.
- **`services/health_checker.py`** has a pre-existing latent bug (calls
  `container.query_items(...)` but never iterates/awaits it, so today's health check never
  actually forces a round-trip) — worth fixing while rewriting rather than porting the bug
  forward.
- **Local dev** — no docker-compose Cosmos emulator reference was found, so it's unclear how
  local dev currently points at the state store; worth checking whether `.env.sample`/local
  setup needs a `postgres` container added as part of this work or is already handled elsewhere.
