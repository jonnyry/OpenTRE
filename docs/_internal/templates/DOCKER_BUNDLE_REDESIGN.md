# Docker Bundles Design

Replacing Porter with plain Docker for TRE v2 infra bundles.

## Context

The current system uses [Porter](https://porter.sh) (CNAB) to package and execute infrastructure bundles. Porter is effectively EOL, introduces a MongoDB dependency solely for installation tracking, and adds complexity that the system doesn't need — Terraform already manages all meaningful state in Azure Storage. This document specifies a lightweight replacement using plain Docker.

## What Porter Was Actually Doing

1. **Image build** — wraps a `Dockerfile.tmpl` with injected mixin binaries (Terraform, Azure CLI)
2. **Parameter/credential resolution** — maps named params to `--var` flags and environment variables
3. **Command dispatch** — `porter install/upgrade/uninstall <id> --reference <image> --param ...`
4. **Output extraction** — `porter installations output list` (reads from MongoDB)
5. **Installation tracking** — MongoDB stores installation state (the only reason Mongo exists)

Everything else — Terraform remote state in Azure Storage, Service Bus messaging, CosmosDB for resource records — is unchanged.

---

## Bundle Structure

Each bundle is a directory of Terraform and shell scripts. No Porter manifest, no `Dockerfile.tmpl`.

```
templates/workspaces/base/
├── bundle.yaml          # metadata + parameter/output declarations (replaces porter.yaml)
├── tf/                  # Terraform files (unchanged)
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
└── scripts/             # action entry points
    ├── install.sh
    ├── upgrade.sh
    ├── uninstall.sh
    └── <custom_action>.sh   # e.g. start.sh, stop.sh
```

No `Dockerfile` lives in the bundle. All tooling is in the shared base image. Bundles are thin content directories.

---

## `bundle.yaml`

Minimal schema — only what the resource processor needs to pass parameters and read outputs.

```yaml
schemaVersion: "1.0"
name: tre-workspace-base
version: 2.8.3
description: "Azure TRE base workspace"

# Parameters the resource processor should inject as env vars.
# Convention: TRE_PARAM_<NAME_UPPERCASE>
parameters:
  - name: tre_id
  - name: id
  - name: azure_location
  - name: tfstate_resource_group_name
  - name: tfstate_storage_account_name
  - name: tfstate_container_name
  - name: enable_airlock
    type: bool
    default: false
  - name: aad_redirect_uris
    type: json          # base64-encoded when passed as env var

# Outputs the bundle writes to /tre/outputs/outputs.json after install/upgrade.
# Format matches terraform output -json: {"key": {"value": ..., "type": ...}}
outputs:
  - name: app_role_id_workspace_owner
    applyTo: [install, upgrade]
  - name: client_id
    applyTo: [install, upgrade]
```

---

## Base Image

A single shared image, `tre-bundle-base`, contains all tooling. Built once and published to ACR.

### `images/tre-bundle-base/Dockerfile`

```dockerfile
FROM --platform=linux/amd64 debian:bookworm-slim

ARG TERRAFORM_VERSION=1.9.8
ARG AZCLI_VERSION=2.70.0

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl unzip jq git ca-certificates gnupg \
    && rm -rf /var/lib/apt/lists/*

# Terraform
RUN curl -fsSL "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
    | unzip -d /usr/local/bin - && chmod +x /usr/local/bin/terraform

# Azure CLI
RUN curl -sL https://aka.ms/InstallAzureCLIDeb | bash

# Shared helper library sourced by every action script
COPY lib/ /tre/lib/

ENTRYPOINT ["/tre/lib/entrypoint.sh"]
```

### `images/tre-bundle-base/lib/entrypoint.sh`

Universal action dispatcher. The container is always invoked with a single argument — the action name.

```bash
#!/usr/bin/env bash
set -euo pipefail

ACTION="${1:-install}"   # install | upgrade | uninstall | <custom>
BUNDLE_DIR="${BUNDLE_DIR:-/bundle}"

source /tre/lib/common.sh

exec "${BUNDLE_DIR}/scripts/${ACTION}.sh"
```

### `images/tre-bundle-base/lib/common.sh`

Shared functions sourced at the top of every action script.

```bash
#!/usr/bin/env bash

# Call at the start of every action script
tre_init() {
    az_login
    tf_init
}

az_login() {
    if [[ "${ARM_USE_MSI:-false}" == "true" ]]; then
        az login --identity --username "${ARM_CLIENT_ID}"
    else
        az login --service-principal \
            --username "${ARM_CLIENT_ID}" \
            --password "${ARM_CLIENT_SECRET}" \
            --tenant "${ARM_TENANT_ID}" >/dev/null
    fi
    az account set --subscription "${ARM_SUBSCRIPTION_ID}"
}

tf_init() {
    # State key mirrors the current porter convention: <tre_id>-<type>-<resource_id>
    local state_key="${TRE_PARAM_TRE_ID}-${TRE_RESOURCE_TYPE:-ws}-${TRE_PARAM_ID}"
    terraform -chdir="${BUNDLE_DIR}/tf" init \
        -backend-config="resource_group_name=${TRE_PARAM_TFSTATE_RESOURCE_GROUP_NAME}" \
        -backend-config="storage_account_name=${TRE_PARAM_TFSTATE_STORAGE_ACCOUNT_NAME}" \
        -backend-config="container_name=${TRE_PARAM_TFSTATE_CONTAINER_NAME}" \
        -backend-config="key=${state_key}" \
        -reconfigure
}

# Reads terraform output -json and writes /tre/outputs/outputs.json
tf_capture_outputs() {
    mkdir -p /tre/outputs
    terraform -chdir="${BUNDLE_DIR}/tf" output -json > /tre/outputs/outputs.json
}
```

---

## Example Bundle Action Script

`templates/workspaces/base/scripts/install.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
source /tre/lib/common.sh

tre_init

terraform -chdir="${BUNDLE_DIR}/tf" apply -auto-approve \
    -var "tre_id=${TRE_PARAM_TRE_ID}" \
    -var "tre_resource_id=${TRE_PARAM_ID}" \
    -var "location=${TRE_PARAM_AZURE_LOCATION}" \
    -var "enable_airlock=${TRE_PARAM_ENABLE_AIRLOCK:-false}"

tf_capture_outputs
```

No Porter templating syntax. No mixins. Just bash.

---

## Resource Processor Changes

Replace `resource_processor/vmss_porter/` with `resource_processor/vmss_docker/`.

The Service Bus message loop in `runner.py` is structurally unchanged — same session-based polling, same status message schema, same error handling patterns. Only the bundle invocation layer changes.

### `commands.py` — key functions

```python
def build_docker_command(msg_body: dict, config: dict, output_dir: str) -> list[str]:
    name = msg_body["name"]        # e.g. tre-workspace-base
    version = msg_body["version"]
    action = msg_body["action"]    # install | upgrade | uninstall | <custom>
    registry = config["registry_server"]

    env_args = []

    # ARM credentials passed directly as standard env vars
    for key in ["ARM_CLIENT_ID", "ARM_CLIENT_SECRET", "ARM_TENANT_ID",
                "ARM_SUBSCRIPTION_ID", "ARM_USE_MSI", "ARM_ENVIRONMENT"]:
        if key in config["bundle_env"]:
            env_args += ["--env", f"{key}={config['bundle_env'][key]}"]

    # Bundle parameters prefixed TRE_PARAM_<NAME_UPPER>
    params = resolve_parameters(msg_body, config)
    for param_name, value in params.items():
        env_args += ["--env", f"TRE_PARAM_{param_name.upper()}={value}"]

    return [
        "docker", "run", "--rm",
        *env_args,
        "--volume", f"{output_dir}:/tre/outputs",
        f"{registry}/{name}:v{version}",
        action,
    ]


async def get_bundle_outputs(output_dir: str) -> list[dict]:
    output_path = os.path.join(output_dir, "outputs.json")
    if not os.path.exists(output_path):
        return []
    with open(output_path) as f:
        tf_outputs = json.load(f)
    # TF output format: {"key": {"value": ..., "type": ...}}
    return [{"name": k, "value": v["value"]} for k, v in tf_outputs.items()]
```

### `runner.py` — invocation change

```python
async def invoke_bundle_action(msg_body: dict, config: dict) -> None:
    resource_id = msg_body["id"]
    output_dir = f"/tmp/tre-outputs/{resource_id}"
    os.makedirs(output_dir, exist_ok=True)

    cmd = build_docker_command(msg_body, config, output_dir)
    returncode, stdout, stderr = await run_command(cmd, config["bundle_env"])

    if returncode != 0:
        # send failure status
        ...
        return

    outputs = await get_bundle_outputs(output_dir)
    # send success status with outputs
    ...
```

### `config.py` — removals

Remove:
- `KEY_VAULT_URL` (Porter secrets backend)
- MongoDB connection string (`porter-db-connection-string`)
- `arm_auth` / `aad_auth` credential set paths

No changes to Service Bus, ACR, or Terraform state configuration.

---

## Build and Publish

```bash
# 1. Build base image once (CI or Makefile)
docker build \
    -t ${REGISTRY}/tre-bundle-base:${BASE_VERSION} \
    images/tre-bundle-base/
docker push ${REGISTRY}/tre-bundle-base:${BASE_VERSION}

# 2. Per-bundle image — a generated or hand-written two-liner
FROM ${REGISTRY}/tre-bundle-base:${BASE_VERSION}
COPY . /bundle
```

Per-bundle images are thin: just the base plus the bundle's `tf/` and `scripts/` directories copied to `/bundle`. Build time is seconds.

**Alternative for development**: bind-mount the bundle directory from a local checkout and run `tre-bundle-base` directly, setting `BUNDLE_DIR` to the mounted path. No per-bundle image build needed during iteration.

---

## What Is Removed

| Current | Removed |
|---|---|
| `porter.yaml` in each bundle | replaced by `bundle.yaml` |
| `Dockerfile.tmpl` in each bundle | deleted (becomes 2-line `FROM`+`COPY`, or generated) |
| Porter CLI on VMSS | deleted |
| `vmss_porter/config.yaml` (MongoDB + KV plugin config) | deleted |
| `arm_auth.json` / `aad_auth.json` credential sets | deleted (env vars passed directly) |
| MongoDB | removed entirely |
| `porter credentials apply` calls | deleted |
| `porter installations output list` | replaced by reading `/tmp/tre-outputs/<id>/outputs.json` |

## What Is Unchanged

| Component | Status |
|---|---|
| Terraform files in each bundle | untouched |
| Azure Storage remote state backend | unchanged |
| Terraform state key convention | unchanged |
| Service Bus message schema | unchanged |
| CosmosDB resource and operation records | unchanged |
| `template_schema.json` per bundle | unchanged (used by API for parameter validation) |
| `runner.py` Service Bus session loop | structurally unchanged |
| Status message format (success/failure/outputs) | unchanged |
| ACR for image storage | unchanged |
