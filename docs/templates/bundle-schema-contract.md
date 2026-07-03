# Porter bundle contract vs `template_schema.json`: what's actually load-bearing

Investigation into `templates/workspaces/base/porter.yaml` and `template_schema.json`, prompted by
a plan to remove Porter and replace it with bare Docker bundles + shell scripts, while keeping a
similar interface contract.

## Background

Running `make bundle-register` merges two sources into one JSON payload that's POSTed to the API:

1. `porter explain -o json` (derived from `porter.yaml`) — top-level keys: `name`, `version`,
   `parameters`, `credentials`, `outputs`, `mixins`, etc.
2. `template_schema.json` — a JSON Schema (draft-07) document with `properties`, `required`,
   `allOf` conditionals, `uiSchema`, `actions`, `customActions`, `pipeline` — merged in under the
   key `json_schema`.

See `devops/scripts/register_bundle_with_api.sh:104`:

```
payload=$(echo "${explain_json}" | jq --slurpfile json_schema template_schema.json ... '. + {"json_schema": $json_schema[0], ...}')
```

## Core finding: the API only ever reads `json_schema`

`ResourceTemplateInCreate` (`api_app/models/schemas/resource_template.py:8-13`) only declares
`name`, `version`, `current`, `json_schema`, `customActions` as fields. Pydantic v1's default
`extra="ignore"` silently drops every other top-level key on parse — so porter's `parameters`,
`credentials`, `outputs`, `mixins`, `porterVersion`, `schemaVersion` never survive into the API at
all.

Confirmed in `create_template` (`api_app/db/repositories/resource_templates.py:117-153`): the
persisted `ResourceTemplate` document is built exclusively from
`template_input.json_schema["title"|"description"|"required"|"authorizedRoles"|"properties"|"uiSchema"|"pipeline"|"allOf"]`
plus `template_input.name/version/current/customActions`.

Resource creation validation is literally `jsonschema.validate()` against the stored
`properties`/`required`/`allOf` (`api_app/db/repositories/resources.py`) — `template_schema.json`
is already doing double duty as both the UI form spec and the server-side validation spec.

## Per-field verdict

| Field | Status |
|---|---|
| `parameters` (porter.yaml) | Dead at the API/UI. Re-queried live by the resource_processor at deploy time (see below) — but only for parameter *names*, not type/default/required. |
| `credentials`, `mixins` (porter.yaml) | Dead everywhere in the registration payload. Porter consumes `credentials` internally via `porter credentials apply`, unrelated to the registered template document. |
| `sensitive` | Only meaningful via `json_schema.properties.<name>.sensitive` → `Property.sensitive` (`api_app/models/domain/resource_template.py:25`), consumed by `mask_sensitive_properties` (`api_app/api/routes/resource_helpers.py:104,143-144`). Porter's own per-parameter `sensitive` flag is never read. |
| `json_schema.properties` / `required` / `allOf` / `uiSchema` | Actively used by both API (validation, `enrich_template` in `api_app/services/schema_service.py:40-73`) and UI (`ui/app/src/models/resourceTemplate.ts`, rendered via `@rjsf/fluent-ui` in `ResourceForm.tsx:168-172`). UI never touches porter's `parameters`. |
| `outputs` (porter.yaml) | Informational only in the registration payload — not referenced by API or resource_processor code. Actual Terraform outputs are captured by Porter internally via `porter installations output list` (`resource_processor/vmss_porter/runner.py:145-157,247-273`), decoupled from this field. |
| `actions` (template_schema.json) | Vestigial — field exists on the `ResourceTemplate` model but is never populated anywhere in the codebase. |
| `customActions` (template_schema.json) | Actively used — drives the resource's context-menu action buttons (`ui/app/src/components/shared/ResourceContextMenu.tsx:232-256`). |
| `pipeline` (template_schema.json) | Actively used — chains one resource's install/upgrade/uninstall into automatic steps on *other* resources (`api_app/db/repositories/operations.py:104-106`, `api_app/service_bus/helpers.py:68-90`). Load-bearing, unlike `actions`. |

## Where porter.yaml's `parameters` list *is* still live

The resource_processor doesn't use the API's stored template at all for this — it re-invokes
`porter explain` itself, live, at deploy time:

- `get_porter_parameter_keys` (`resource_processor/helpers/commands.py:160-193`) runs `porter
  explain --reference ... -o json` and extracts just the parameter *names* (`item["name"]`),
  ignoring type/default/required metadata entirely.
- `build_porter_command` (`resource_processor/helpers/commands.py:79-142`) resolves each name's
  *value* by checking, in priority order: the resource's stored properties
  (`msg_body["parameters"]`), the resource_processor's own config, the message body root (e.g.
  resource `id`), a `user_`-prefix convention, then a handful of hardcoded special cases
  (`mgmt_acr_name`, `workspace_id`, `arm_environment`, etc. — `commands.py:196-219`). Only found
  values get passed as `--param name=value`.

Crucially, **porter.yaml's `parameters` list is a strict superset of `template_schema.json`'s
`properties`** — it has ~20 extra entries (`tre_id`, `id`, `azure_location`,
`tfstate_resource_group_name`, `core_api_client_id`, `workspace_owner_object_id`,
`arm_environment`, etc.) that never appear in `template_schema.json` at all. These are
platform-injected plumbing values, not user-facing resource state, resolved by name-matching
against config/msg_body rather than any declared type/default/required.

## Recommendation for the Porter-removal design

Don't fold `porter.yaml` wholesale into `template_schema.json`. The two documents solve different
problems:

- `template_schema.json` (`properties`/`required`/`allOf`/`uiSchema`/`customActions`/`pipeline`) —
  what a human configures, what gets persisted as resource state, what's validated server-side.
  This is already the real interface contract in production; keep it as-is. Drop `actions` (dead).
- `porter.yaml`'s `parameters` list — what the deploy script needs as inputs, including
  platform-injected plumbing the user never sees. This concept doesn't need to survive as a
  declared manifest once Porter itself is gone.

Since a hand-written shell script (not generic CNAB tooling) will be driving the bundle, there's no
need for an upfront declared parameter list at all: have the runner pass everything it knows
(resource properties + resource_processor config) as environment variables unconditionally, and
let each bundle's script reference only the ones it needs. This eliminates the "second parameter
list" concept rather than replicating it.

For `outputs`: since Porter's internal output capture goes away too, the replacement script will
need its own explicit way to report outputs back to the runner (e.g. writing a JSON file that the
runner reads after the script exits), as there's no existing "declared outputs" consumer to
preserve from the current registration payload.
