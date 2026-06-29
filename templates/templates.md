# Templates

Templates are Docker images that deploy and manage TRE resources (workspaces, workspace services, shared services). They replace the Porter CNAB bundles used in the original AzureTRE.

---

## Structure

```
templates/
├── base-template/          # Base image all templates extend
│   ├── Dockerfile
│   ├── template.yaml
│   └── lib/
│       ├── common.sh       # Shared shell helpers (az login, tofu init, output capture)
│       └── entrypoint.sh   # Dispatches to scripts/<action>.sh
├── workspaces/
│   ├── base/
│   │   ├── Dockerfile
│   │   ├── template.yaml
│   │   └── tf/             # Terraform/OpenTofu code
│   └── unrestricted/
│       └── ...
├── workspace-services/
├── shared-services/
├── build-templates.sh      # Builds and pushes all template images to ACR
└── templates.env           # Lists which templates to build
```

Each template directory contains a `template.yaml` and a `Dockerfile`. Child templates extend the base image via `ARG BASE_IMAGE` / `FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}`.

---

## Image Naming

Images are built and pushed to ACR by `build-templates.sh` using the convention:

```
<ACR_FQDN>/opentre/templates/<name>:<version>
```

Where `name` and `version` come from the template's `template.yaml`. The template name must match its directory path relative to `templates/` — e.g. a template named `workspaces/base` must live at `templates/workspaces/base/`. This is validated at build time.

Examples:
- `myacr.azurecr.io/opentre/templates/base-template:1.0.0`
- `myacr.azurecr.io/opentre/templates/workspaces/base:1.0.0`
- `myacr.azurecr.io/opentre/templates/workspaces/unrestricted:1.0.0`

---

## template.yaml Schema

```yaml
schemaVersion: "1.0"
name: workspaces/base        # Must match directory path
templateType: workspace       # workspace | workspace-service | shared-service
version: 1.0.0
description: "..."

parameters:
  - name: opentre_id
  - name: azure_location

outputs:
  - name: app_role_id_workspace_owner
    applyTo: [install, upgrade]
  - name: client_id
    applyTo: [install, upgrade]
```

---

## Actions

The base `entrypoint.sh` receives the action as its first argument and dispatches to the corresponding script in the template:

```
scripts/
├── install.sh
├── upgrade.sh
└── uninstall.sh
```

Custom actions beyond the three standard ones can be added as additional scripts.

---

## Base Image Helpers (`lib/common.sh`)

Every action script sources `common.sh` and calls `tre_init` at the start:

```bash
source /lib/common.sh
tre_init   # logs in to Azure, initialises OpenTofu backend
```

Available helpers:

| Function | Description |
|---|---|
| `tre_init` | Calls `az_login` and `tf_init` |
| `az_login` | Logs in via MSI or service principal depending on `ARM_USE_MSI` |
| `tf_init` | Initialises OpenTofu with remote state in Azure Blob Storage |
| `tf_capture_outputs` | Writes `tofu output -json` to `/tre/outputs/outputs.json` |

---

## Resource Processor Invocation

The Resource Processor constructs the image reference from the Service Bus message and config, then runs the container:

```python
image = f"{config['registry_server']}/opentre/templates/{msg['name']}:{msg['version']}"
```

```
docker run --rm \
  --env TRE_PARAM_<NAME>=<value> \
  <image> <action>
```

Outputs are read from `/tre/outputs/outputs.json` after the container exits (via a mounted volume or `docker cp`).
