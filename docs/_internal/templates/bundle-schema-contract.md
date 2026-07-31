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

## Draft replacement manifest (porter.yaml successor)

Proposed shape — a slim manifest sitting alongside `template_schema.json` (not replacing it),
scoped purely to what the deploy-time runner needs:

```yaml
schemaVersion: "1.0"
name: workspaces/base
templateType: workspace
version: 1.0.0
description: "OpenTRE base workspace"

parameters:
  - source: rp
    names:
      - tre_id
      - tre_resource_id  # special - injected by the pipeline
      - azure_tenant_id
      - azure_subscription_id
      - azure_client_id
      - azure_location
      - core_resource_group_name
      - mgmt_resource_group_name
      - mgmt_storage_account_name
      - mgmt_tfstate_container_name
      - rp_msi_name
      - api_msi_name
      - api_client_id
      - ui_client_id
      - auto_grant_workspace_consent
      - enable_airlock_malware_scanning
      - airlock_malware_scan_result_topic_name
      - workspace_owner_object_id  # special - injected by the api
  - source: ui
    names:
      - address_spaces
      - shared_storage_quota
      - create_aad_groups
      - aad_redirect_uris
      - app_service_plan_sku
      - enable_airlock
      - storage_account_redundancy
      - enable_backup
      - enable_dns_policy

outputs:
  - name: app_role_id_workspace_owner
    applyTo: [install, upgrade]
  - name: client_id
    applyTo: [install, upgrade]

actions:
  - name: install
    script: scripts/install.sh
  - name: upgrade
    script: scripts/upgrade.sh
  - name: uninstall
    script: scripts/uninstall.sh
```

This answers the earlier "one file or two" question directly: keep two files. This manifest is
the deploy-time execution contract (system plumbing + which script runs which action);
`template_schema.json` stays the user-facing/API contract (`properties`/`required`/`allOf`/
`uiSchema`/`customActions`/`pipeline`).

### Review of the draft

**Good:**

- `source: rp` / `source: ui` split cleanly maps onto the two-tier distinction below (platform
  plumbing vs user-configured properties already owned by `template_schema.json`).
- `templateType` replaces the `--bundle-type` CLI arg / `resourceType`.
- `actions: name -> script` is a clean bare-docker equivalent of porter's mixin-based
  install/upgrade/uninstall steps — the script itself now owns whatever multi-step sequencing
  porter.yaml previously expressed across mixins (terraform, then az login, then exec a helper
  script).
- Dropping `mixins` and `credentials` as their own top-level sections is correct — mixins are a
  porter-specific concept with no successor needed; credentials likely fold into the `rp` bucket
  or a fixed universal env-var set (see below).

**Gaps found in review:**

1. **No `required`/`default` per entry — this was the actual point of keeping a parameters list.**
   A bare list of names can't drive fail-fast validation. Needs at minimum a required/optional
   split, e.g.:

   ```yaml
   parameters:
     - source: rp
       required:
         - tre_id
         - azure_tenant_id
       optional:
         azure_environment: AzureCloud
         arm_use_msi: false
   ```

2. **The `ui` list must stay in sync with `template_schema.json` and the actual script — nothing
   enforces this today.** The draft omits `auth_type`, `client_id`, `client_secret`,
   `address_space_size`, `address_space`, `register_aad_application`,
   `deploy_to_another_subscription`, `workspace_subscription_id`, all of which the current
   `porter.yaml` install step passes as terraform vars. Same class of risk as the
   `shared_storage_quota` default mismatch above — worth having registration-time tooling assert
   `ui.names ⊆ template_schema.json.properties` at minimum.

3. **Secrets (`auth_client_secret`, `azure_client_secret`) aren't placed anywhere in the draft.**
   Decide explicitly: either `rp` entries marked `sensitive: true`, or — probably better — not
   declared per-bundle at all, since every bundle needs Azure/AAD auth. The runner could just
   always inject a fixed, universal set of secret env vars, mirroring what
   `porter credentials apply` does today (`resource_processor/helpers/commands.py:59-71`), rather
   than making it opt-in per bundle.

4. **`actions` vs `template_schema.json`'s `customActions` relationship needs to be explicit.**
   `customActions` is UI-facing (drives context-menu buttons, name+description only). This
   manifest's `actions:` is the natural "name → script" execution mapping, which means it needs an
   entry for every custom action too (e.g. a VM's `disable` action), not just
   install/upgrade/uninstall.

5. **Output-reporting mechanism is undefined.** The manifest declares *which* outputs are
   expected, not *how* `scripts/install.sh` communicates them back — Porter had its own internal
   capture. Needs a convention (e.g. script writes a JSON file to a fixed path on exit, or the
   runner scrapes structured stdout) before this section is actionable.

6. **`tre_resource_id`/`workspace_owner_object_id` are marked `# special` via comment only.**
   A comment doesn't drive resolution logic. If these are genuinely resolved differently (from the
   queue message root, not static resource_processor config), give them a real distinct `source`
   (e.g. `pipeline`), or make sure the `rp` resolver has a defined fallback chain (config → message
   root) matching what `build_porter_command` already does today (`commands.py:87-109`), rather
   than leaving it implicit.

### Types / sensitive / required — follow-up

**Types: not needed.** Nothing in this design validates or coerces by declared type. For
`ui`-sourced params, type already lives in `template_schema.json.properties[name].type`, and the
resolved value arrives already-typed (bool/int/str/list/dict) from the stored resource document.
For `rp`-sourced params, the resource_processor's own config is already native-typed. Porter needed
`type` because CNAB's `--param` interface is stringly-typed and porter had to cast back — that
round-trip doesn't exist when injecting straight into a subprocess env dict (keep the existing
base64-encode-if-list-or-dict trick from `commands.py:113-118`, driven by `isinstance()` at
injection time, not a declared schema type).

**Sensitive: yes, but only need to add it for the `rp` bucket.** `ui`-sourced sensitivity is
already declared once, correctly, in `template_schema.json.properties[name].sensitive` (that's
what drives `mask_sensitive_properties` today) — don't redeclare it here, have the runner consult
that file when deciding whether to mask a value in logs. The real gap is `rp`-sourced secrets
(`auth_client_secret`, `azure_client_secret`), which have no other schema declaring them sensitive
— see gap #3 above.

**All required: too much, for a reason found by checking current behaviour, not just intuition.**
`build_porter_command` (`commands.py:111-112`) skips passing `--param` for any value it can't
resolve — *"porter will complain anyway about missing parameters."* That's load-bearing: **Porter
substitutes its own declared `default` from `porter.yaml`** when the resource_processor supplies no
value. That's why `porter.yaml` duplicates a `default:` for nearly every parameter — not just
documentation, the actual fallback mechanism. Remove Porter and that fallback disappears unless
something replaces it. So:

- **`rp` bucket** — reasonable to mark (nearly) everything required, since the resource_processor
  fully controls that source and can guarantee defaults are pre-populated in its own config before
  the presence check runs.
- **`ui` bucket** — do not mark everything required, for two distinct reasons:
  1. Genuinely conditional properties (`client_id`/`client_secret` only when `auth_type: Manual`,
     `address_space` only when `address_space_size: custom`, `workspace_subscription_id` only when
     `deploy_to_another_subscription: true`, `airlock_review_config` only when review VMs are
     configured) are legitimately absent depending on other fields — exactly what
     `template_schema.json`'s `allOf`/`if`/`then` blocks encode. Flattening them to required would
     reject every ordinary Automatic-auth workspace.
  2. Properties with a plain schema default (`enable_airlock`, `storage_account_redundancy`,
     `app_service_plan_sku`, etc.) aren't guaranteed present in the stored resource document
     either — `_validate_resource_parameters` (`api_app/db/repositories/resources.py:50-51`) just
     runs `jsonschema.validate()`, which does not backfill `default` into the instance. Today
     Porter papers over this via its own fallback default. The replacement runner needs to: only
     mark fields required that are unconditionally required per `template_schema.json`'s top-level
     `required` array, and for everything else, fall back to that property's `default` from
     `template_schema.json` when the value is absent, rather than treating "missing" as an error.
