# OpenTRE PostgreSQL state-store schema (dbmate)

[dbmate](https://github.com/amacneil/dbmate) migrations for the Cosmos DB → Azure Database for
PostgreSQL migration. Rationale, identity model, and deployment design are in
[`docs/AzureTRE/AZURETRE_POSTGRES_FEASIBILITY.md`](../../docs/AzureTRE/AZURETRE_POSTGRES_FEASIBILITY.md).

> Status: **Stage 1 artifact**. The Postgres server is deployed but the API still uses Cosmos
> (both are provisioned in parallel until the Stage 2 API rewrite).

## Layout

Migrations live in [`sql/migrations/`](sql/migrations/) and are applied in filename order by
dbmate. Files use dbmate's sequential-number convention (`00001_`, `00002_`, ...) rather than its
default timestamp prefixes — dbmate sorts by filename either way, so plain sequential numbering
works fine as long as new migrations keep incrementing it. They are run by
[`migrate-db.sh`](../migrate-db.sh) (`make migrate-db`), which authenticates to the server as a
member of the Postgres Entra administrator group (`POSTGRES_ADMIN_GROUP_NAME`), using an Entra
access token as the password.

| Migration | Purpose | Notes |
|---|---|---|
| `00001_extensions.sql` | `pgcrypto` (uuid default) + `pg_trgm` (resourcePath search) | requires `azure.extensions` allow-list (see below) |
| `00002_schema.sql` | schema `opentre` + one table per Cosmos container, with indexes matching the API's query filters | document-store shape `id / data(jsonb) / etag` |
| `00003_roles_and_grants.sql` | maps the API managed identity to a non-admin role (by **object id**) and grants **DML only** on `opentre` | templated placeholders, rendered by `migrate-db.sh` before dbmate runs |

## Placeholders

`00003` is templated with `${api_principal_name}` / `${api_principal_id}` / `${db_name}`.
dbmate has no placeholder support of its own, so `migrate-db.sh` renders these through
`envsubst` into a temp directory before invoking dbmate:

| Placeholder | Value |
|---|---|
| `${api_principal_name}` | display name of the API managed identity, e.g. `id-api-<treid>` |
| `${api_principal_id}` | object (principal) id of that managed identity |
| `${db_name}` | the application database name |

## Table shape (document store)

```
id    TEXT   PRIMARY KEY   -- document id
data  JSONB  NOT NULL      -- full document body, WITHOUT _etag
etag  TEXT   NOT NULL      -- optimistic-concurrency token (replaces Cosmos _etag)
```

The API base repository (Stage 2) merges `{"_etag": etag}` back into `data` on read so
existing pydantic models deserialize unchanged, and updates with
`... WHERE id=$1 AND etag=$2`, treating `rowcount=0` as a precondition failure.

## Prerequisites (handled by Terraform, Stage 1)

- Extensions allow-listed via the `azure.extensions` server parameter (`PGCRYPTO,PG_TRGM`)
  before `00001` runs.
- Entra authentication enabled and `POSTGRES_ADMIN_GROUP_NAME` set as the Entra admin (a
  **group**, not an individual user or service principal — see below).
- The server is otherwise private-endpoint-only (`public_network_access_enabled = false`
  in Terraform, no standing firewall rules). `migrate-db.sh` temporarily flips public
  access on and opens a firewall rule for the deploy agent's IP before migrating, then
  reverses both on exit (even on failure) — see
  [`az-pg-add-network-exception.sh`](../common/libraries/az-pg-add-network-exception.sh).
  This is an out-of-band change from Terraform's perspective; the next `tofu apply`
  will simply re-assert `public_network_access_enabled = false`.

## Authenticating as the migrator

The Postgres Entra administrator is configured as a **group** (`POSTGRES_ADMIN_GROUP_NAME`),
not an individual identity, so that both interactive deploys (a human via `az login`) and CI
deploys (a GitHub Actions service principal) can migrate without any per-principal branching.

Per Microsoft's [Entra group-login rules](https://learn.microsoft.com/en-us/azure/postgresql/security/security-entra-configure#authenticate-with-microsoft-entra-id-as-a-group-member),
with group sync disabled (our default), members connect using **the group's own display name**
as the PostgreSQL username — not their individual UPN/object id — and their own access token as
the password. dbmate takes the whole connection as a single `DATABASE_URL`, so the username and
token are URL-encoded and combined:

```bash
ACCESS_TOKEN="$(az account get-access-token --resource-type oss-rdbms --query accessToken -o tsv)"
export DATABASE_URL="postgres://<url-encoded POSTGRES_ADMIN_GROUP_NAME>:<url-encoded ACCESS_TOKEN>@<pg-fqdn>:5432/<db_name>?sslmode=require"

dbmate --migrations-dir ./sql/migrations --no-dump-schema migrate
```

`DATABASE_URL` is exported rather than passed via dbmate's `--url` flag, so the access token
never appears in the process list (e.g. `ps aux`).

The signed-in principal (human or service principal) must be a member of that group; only its
own token is used as the password, but the group's display name is always the connection
username, regardless of who's connecting. Object IDs are only used as internal mapping
parameters (e.g. in `pgaadauth_create_principal_with_oid` in `00003`) — they aren't accepted as
a literal connection username.

## Ongoing migrations

Add new `<n+1>_<description>.sql` files here, using dbmate's `-- migrate:up` / `-- migrate:down`
annotations (a `-- migrate:down` marker is required even if left empty — none of these
migrations currently implement a real rollback). dbmate's `schema_migrations` table makes
application idempotent and ordered. The `ALTER DEFAULT PRIVILEGES` in `00003` means tables
created by later migrations are automatically usable by the runtime role with no extra grant.
