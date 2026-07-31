# API SQL query inventory

Every SQL query-building site in `services/api`, as of the Cosmos DB → PostgreSQL migration.
Generic CRUD lives once in `db/repositories/base.py` and is inherited by every repository;
everything else is repo-specific read logic. All queries use `psycopg` `%(name)s` parameter
binding against the `opentre` schema (see [`DB-README.md`](DB-README.md)).

## `db/repositories/base.py` — generic CRUD (used by all repos)

| Method | Query |
|---|---|
| `read_item_by_id` | `SELECT data, etag FROM {table} WHERE id = %(id)s` |
| `save_item` | `INSERT INTO {table} (id, data) VALUES (%(id)s, %(data)s)` |
| `update_item` | `INSERT INTO {table} (id, data) VALUES (...) ON CONFLICT (id) DO UPDATE SET data = excluded.data, etag = gen_random_uuid()::text` |
| `update_item_with_etag` | `UPDATE {table} SET data = %(data)s, etag = gen_random_uuid()::text WHERE id = %(id)s AND etag = %(etag)s RETURNING data, etag` |
| `upsert_item_with_etag` | same `INSERT ... ON CONFLICT` as `update_item`, but with `WHERE {table}.etag = %(etag)s RETURNING data, etag` |
| `update_item_dict` | same `INSERT ... ON CONFLICT` pattern, dict input instead of a model |
| `delete_item` | `DELETE FROM {table} WHERE id = %(id)s` |

## `db/events.py`
- `wait_for_database_ready`: `SELECT version FROM public.schema_migrations ORDER BY version DESC LIMIT 1`

## `db/repositories/resources.py` (`ResourceRepository` — base for all resource types)
- `_active_resources_by_type_query`: `... WHERE COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s AND data->>'resourceType' = %(resourceType)s` ⚠️✅
- `_active_resources_by_id_query`: `... WHERE COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s AND id = %(resourceId)s` ⚠️✅
- `get_active_resource_by_template_name`: `... WHERE data->>'templateName' = %(templateName)s AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s AND COALESCE(data->>'deploymentStatus', '') != %(failedStatus)s LIMIT 1` ⚠️✅
- `get_resource_dependency_list`: `... WHERE data->>'resourcePath' ILIKE '%%' || %(resourcePath)s || '%%' AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` (trigram-indexed substring search) ⚠️✅

## `db/repositories/resources_history.py`
- `resource_history_query`: `... WHERE data->>'resourceId' = %(resourceId)s`

## `db/repositories/shared_services.py`
- `shared_service_query`: `... WHERE data->>'resourceType' = %(resourceType)s AND id = %(sharedServiceId)s`
- `active_shared_services_query`: `... WHERE COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s AND data->>'resourceType' = %(resourceType)s` ⚠️✅
- `active_shared_service_with_template_name_query`: adds `AND COALESCE(data->>'deploymentStatus', '') != %(failedStatus)s AND data->>'templateName' = %(templateName)s` ⚠️✅
- `get_shared_service_by_id`: `shared_service_query` + `AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅

## `db/repositories/workspaces.py`
- `workspaces_query_string`: `... WHERE data->>'resourceType' = %(resourceType)s`
- `active_workspaces_query_string`: adds `AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅
- `get_workspace_by_id`: `workspaces_query_string` + `AND id = %(workspaceId)s AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅

## `db/repositories/workspace_services.py`
- `workspace_services_query`: `... WHERE data->>'resourceType' = %(resourceType)s AND data->>'workspaceId' = %(workspaceId)s`
- `active_workspace_services_query`: adds `AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅
- `get_workspace_service_by_id`: `workspace_services_query` + `AND id = %(serviceId)s AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅

## `db/repositories/user_resources.py`
- `user_resources_query`: `... WHERE data->>'resourceType' = %(resourceType)s AND data->>'parentWorkspaceServiceId' = %(serviceId)s AND data->>'workspaceId' = %(workspaceId)s`
- `active_user_resources_query`: adds `COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` up front ⚠️✅
- `get_user_resource_by_id`: `user_resources_query` + `AND id = %(resourceId)s AND COALESCE(data->>'deploymentStatus', '') != %(deletedStatus)s` ⚠️✅

## `db/repositories/operations.py`
- `operations_query`: base `SELECT data, etag FROM {table} WHERE` (callers append the rest)
- `get_operation_by_id`: `+ id = %(id)s`
- `get_my_operations`: `+ data#>>'{user,id}' = %(userId)s AND data->>'status' IN (%(status_0)s, ...) ORDER BY (data->>'createdWhen')::float ASC`
- `get_operations_by_resource_id`: `+ data->>'resourceId' = %(resourceId)s`
- `resource_has_deployed_operation`: `+ data->>'resourceId' = %(resourceId)s AND ((data->>'action' = %(installAction)s AND data->>'status' = %(deployedStatus)s) OR (data->>'action' = %(upgradeAction)s AND data->>'status' = %(updatedStatus)s))`

## `db/repositories/resource_templates.py`
- `_template_by_name_query`: `... WHERE data->>'resourceType' = %(resourceType)s AND data->>'name' = %(name)s`
- `get_templates_information`: `SELECT jsonb_build_object('name', data->>'name', 'title', ..., 'description', ..., 'authorizedRoles', data->'authorizedRoles') AS data, etag FROM {table} WHERE data->>'resourceType' = %(resourceType)s AND (data->>'current')::boolean = true` (+ optional `parentWorkspaceService` filter)
- `get_current_template`: `_template_by_name_query` + `AND (data->>'current')::boolean = true` (+ optional `parentWorkspaceService`)
- `get_template_by_name_and_version`: `_template_by_name_query` + `AND data->>'version' = %(version)s` (+ optional `parentWorkspaceService`)
- `get_all_template_versions`: `SELECT jsonb_build_object('version', data->>'version') AS data, etag FROM {table} WHERE data->>'name' = %(name)s`

## `db/repositories/airlock_requests.py`
- `airlock_requests_query`: base `SELECT data, etag FROM {table}` (no `WHERE`)
- `get_airlock_requests`: dynamically appends any of `data->>'workspaceId' = %(workspaceId)s`, `data#>>'{createdBy,id}' = %(userId)s`, `data->>'status' = %(status)s`, `data->>'type' = %(type)s`, then optional `ORDER BY data->>'<field>' ASC|DESC` where `<field>` is checked against the `_AIRLOCK_REQUEST_ORDERABLE_FIELDS` allow-list before being spliced into the SQL text
- `get_airlock_request_by_id`: uses `base.read_item_by_id` (not a separate query)

## ⚠️ NULL-comparison bug on `!=` filters (fixed ✅)

The queries marked ⚠️ filter with `data->>'deploymentStatus' != %(deletedStatus)s` (or
`!= %(failedStatus)s`). Postgres `!=` uses three-valued logic: `NULL != 'deleted'` evaluates to
`NULL`, not `TRUE`, so a row whose `deploymentStatus` is absent/null is silently excluded by
these filters — it reads as "not found" rather than "not deleted."

This bit us for real: a freshly-created resource had no `deploymentStatus` set until the
resource processor reported its first status back over Service Bus, making it invisible to
these queries (404 "does not exist") for that whole window. Confirmed empirically (against both
the Cosmos DB Linux emulator and a real Cosmos account) that Cosmos DB's `!=` operator does
**not** have this problem — it treats an explicit JSON `null` as simply "not equal," so the
identical query text behaved differently on Cosmos than it does on Postgres. This is a genuine
behavioral divergence introduced by the migration, not a preexisting bug that went unnoticed.

Two fixes were applied, addressing different parts of the problem:

1. **Write-side fix** — `api/routes/resource_helpers.py`'s `save_and_deploy_resource` sets
   `deploymentStatus = Status.AwaitingDeployment` before saving, so the column is never null
   from the moment a resource is created. This is the correct fix independent of database
   engine: a resource that's just been queued for deployment genuinely *is* "awaiting
   deployment," not "status unknown," so this is a data-modelling correction, not a workaround.
2. **Query-side hardening** — all 12 sites marked ⚠️✅ above were changed from
   `data->>'deploymentStatus' != %(param)s` to `COALESCE(data->>'deploymentStatus', '') !=
   %(param)s`, so a null value is treated as "not equal" (matching the old Cosmos behaviour)
   regardless of whether the write path remembers to set an initial status. `COALESCE` was
   chosen over the more idiomatic `IS DISTINCT FROM` for readability/familiarity — both are
   NULL-safe and there's no meaningful performance difference for this kind of low-selectivity
   filter (neither uses an index well; both drive a sequential scan either way).

### Audit: is anything else affected?

Before treating this as closed, every `data->>'field'`/`data#>>'{path}'` reference across all 10
repository files was extracted and cross-checked:

- **`!=` is only ever used against `deploymentStatus`/`failedStatus`.** No other field in the
  codebase is compared with `!=` or `<>`, so the COALESCE sweep above is exhaustive, not partial.
- **`=` comparisons don't have this problem, confirmed empirically** against the live Cosmos
  test account: `deploymentStatus = 'deployed'`, `= 'deleted'`, and `= 'awaiting_deployment'`
  were each run against a null-status document, and none of them falsely matched it. This makes
  sense semantically as well as empirically — `=` *wants* null excluded ("status equals X"
  should skip an unset status), whereas `!=` *wants* null included ("status isn't 'deleted'"
  should include an unset status) — so only `!=` was ever at risk of this divergence.
- **Every other field referenced in a query (`resourceType`, `templateName`, `workspaceId`,
  `resourceId`, `action`, `name`, `version`, `current`, etc.) is a required, non-`Optional` field
  on its Pydantic model**, always set at object construction. `deploymentStatus` was the only
  field in the entire domain model that's `Optional[str] = None` *and* referenced in a query
  filter — the one field that starts genuinely unset and gets populated asynchronously later.
  That's not a coincidence the sweep got lucky on; it's the specific shape of field that creates
  this class of bug, and no other field in the schema currently has that shape.

**Conclusion: this sweep is complete for the current schema**, not just the sites we happened to
trip over. If a future field is added with the same "starts null, populated later" shape and
gets used in a `!=` filter, the same class of bug would reappear for that field — worth keeping
in mind as a review point for future schema/query changes rather than something to re-audit
mechanically each time.
