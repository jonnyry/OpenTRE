# AzureTRE Project Summary

> Generated 2026-06-07. Use this document to brief a new context window on the project without re-scanning the repo.

---

## What is AzureTRE?

Azure Trusted Research Environment (AzureTRE) is an open-source platform that deploys a secure, network-isolated research environment on Azure. It is designed for health data and other sensitive data workloads, allowing researchers to access and analyse data without risk of exfiltration. It is currently maintained by CGI in partnership with Microsoft.

Key features:
- Self-service workspace provisioning (no dependency on IT teams)
- Airlock — the only sanctioned mechanism to import/export data, with human approval and optional malware scanning
- Package/source mirroring (Nexus, Gitea) for offline research environments
- Cost reporting via Azure Cost Management tags
- Extensible workspace template system (Porter bundles)
- Microsoft Entra ID authentication throughout

---

## Cost Reality Check

A baseline TRE instance (no workspaces, no compute) costs approximately **£20,000–$25,000/year**, driven by:

| Component | Est. Monthly Cost | Notes |
|---|---|---|
| Azure Firewall (Standard) | ~$912 | Biggest fixed cost; Basic SKU supported for dev |
| Service Bus Premium (1 MU) | ~$668 | Mandatory for session-enabled queues |
| Azure Bastion (Basic) | ~$140 | Can use Developer SKU or omit |
| Application Gateway Standard_v2 | ~$82 base + CUs | + capacity units when in use |
| App Service Plan P1v3 | ~$120 | Hosts API + Airlock Processor + Gitea + Nexus |
| VM Scale Set (Resource Processor) | ~$35 | Standard_B2s × 1 instance |
| Log Analytics + App Insights | ~$50–$200 | Depends on data ingestion volume |
| Key Vaults (core + per workspace) | ~$5 each | |
| Cosmos DB SQL (serverless) | ~$5–$30 | Very cheap at low volume |
| Cosmos DB MongoDB (serverless) | ~$5–$20 | Porter state only |
| Storage accounts (multiple) | ~$10–$30 | Airlock staging accounts |

**Per-workspace add-ons:** Each workspace adds ~$150–500/month (VNet, Key Vault, storage, App Service Plan, Guacamole App Service, Log Analytics workspace).

---

## Repository Structure

```
AzureTRE/
├── api_app/                    # TRE API (FastAPI, Python)
│   ├── api/routes/             # REST endpoints
│   ├── db/repositories/        # Cosmos DB access layer
│   ├── models/                 # Pydantic domain models
│   ├── service_bus/            # SB sender + status receiver
│   └── services/               # Auth, logging, Azure cost
│
├── resource_processor/         # VMSS Porter Runner (Python)
│   ├── vmss_porter/runner.py   # Main SB consumer + Porter orchestrator
│   ├── shared/config.py        # Configuration
│   └── helpers/commands.py     # Porter command construction
│
├── airlock_processor/          # Azure Functions app (Python)
│   ├── StatusChangedQueueTrigger/   # SB queue → blob copy logic
│   ├── BlobCreatedTrigger/          # EventGrid → status update
│   ├── ScanResultTrigger/           # Malware scan callback
│   └── DataDeletionTrigger/         # Cleanup blobs
│
├── core/terraform/             # Core infrastructure Terraform
│   ├── main.tf                 # Top-level module composition
│   ├── servicebus.tf           # SB Premium namespace + 2 session queues
│   ├── statestore.tf           # Cosmos DB SQL (TRE state)
│   ├── cosmos_mongo.tf         # Cosmos DB MongoDB (Porter state)
│   ├── api-webapp.tf           # API App Service
│   ├── firewall/               # Azure Firewall + policy + rules
│   ├── appgateway/             # Application Gateway (Standard_v2 or WAF_v2)
│   ├── network/                # VNet, subnets, NSGs, DNS zones, route tables
│   ├── airlock/                # Airlock infrastructure (EventGrid, SB queues, storage)
│   ├── azure-monitor/          # Log Analytics, AMPLS, App Insights
│   └── resource_processor/vmss_porter/  # VMSS definition
│
├── templates/
│   ├── workspaces/             # Workspace Porter bundles (base, unrestricted, airlock-review)
│   ├── workspace_services/     # Service Porter bundles (Guacamole, AzureML, Gitea, etc.)
│   └── shared_services/        # Shared service bundles (Nexus, Gitea, Firewall, Certs)
│
├── ui/app/                     # React/TypeScript frontend (Vite)
├── cli/                        # Python CLI for TRE management
└── e2e_tests/                  # pytest end-to-end tests
```

---

## Architecture Overview

### Hub-Spoke Networking

```
Internet
  ↓
Application Gateway (single public IP, TLS termination)
  ↓ /api/* → TRE API App Service
  ↓ /     → Static Web (React UI in Storage Account)

Core VNet (hub) subnets:
  AzureBastionSubnet     — Bastion host for admin SSH/RDP
  AppGwSubnet            — Application Gateway
  AzureFirewallSubnet    — Azure Firewall (all egress routes here)
  AzureFirewallMgmtSubnet — Firewall management (Basic/force-tunnel)
  ResourceProcessorSubnet — VMSS Porter + private endpoints for SB/Cosmos
  WebAppSubnet           — TRE API App Service VNet integration
  SharedSubnet           — Shared services (Gitea, Nexus, private endpoints)
  AirlockStorageSubnet   — Airlock staging storage accounts
  AirlockEventsSubnet    — EventGrid topics (custom)
  AirlockNotificationSubnet — Airlock notification processor

Workspace VNets (spokes, one per workspace):
  ServicesSubnet         — Workspace services (Guacamole, AzureML, etc.)
  AirlockProcessorSubnet — Workspace airlock resources
  (peered to Core VNet)
```

All VMs/services have a default route pointing to the Firewall for egress. Only explicitly-listed FQDNs/IPs pass through.

### Composition Service (provisioning pipeline)

```
User → TRE API → Cosmos DB (save desired state)
                ↓
         Service Bus (workspacequeue, session_id=resource_id)
                ↓
         Resource Processor (VMSS, Python)
                ↓
         Porter bundle (Docker container from ACR)
                ↓
         Terraform → Azure Resource Manager (provision workspace)
                ↓
         Porter state → Cosmos DB MongoDB
                ↓
         Service Bus (deploymentstatus, session_id=operation_id)
                ↓
         TRE API (status receiver background thread) → Cosmos DB
```

**Session-based ordering is critical**: `workspacequeue` and `deploymentstatus` both have `requires_session = true`. The `session_id` for workspacequeue is the `resource_id`, ensuring that deployments of the same workspace are serialised. The `session_id` for deploymentstatus is the `operation_id`. This pattern requires **Service Bus Premium** SKU — sessions are not available on Basic/Standard.

The Resource Processor runs multiple parallel processes (default 5 per VMSS instance), each independently competing for available sessions — allowing concurrent deployment of *different* workspaces.

### Airlock (data import/export)

Airlock is an event-driven pipeline using Azure Functions, EventGrid, Service Bus, and Storage Accounts.

**Import flow** (external → workspace):
```
Researcher uploads file → stalimex (external SA, public)
Researcher submits request via API
→ EventGrid blob-created event on stalimip
→ SB queue → Azure Function (StatusChangedQueueTrigger)
→ [optional] Malware scan via Defender for Storage
→ Human review (Airlock Manager)
→ Approved → data copied to stalimapp (workspace SA)
```

**Export flow** (workspace → external):
```
Researcher uploads to stalexint (workspace SA, private)
→ Request submitted → copy to stalexip
→ [optional] Malware scan
→ Human review
→ Approved → copy to stalexapp (public SA, SAS token)
```

**Storage accounts per TRE core (airlock):**
- `stalimex` — import external (public)
- `stalimip` — import in-progress (core VNet)
- `stalimrej` — import rejected (core VNet)
- `stalimblocked` — import blocked (core VNet)
- `stalexapp` — export approved (public)

**Storage accounts per workspace (airlock):**
- `stalimapp` — import approved (workspace VNet)
- `stalexint` — export internal (workspace VNet)
- `stalexip` — export in-progress (workspace VNet)
- `stalexrej` — export rejected (workspace VNet)
- `stalexblocked` — export blocked (workspace VNet)

**EventGrid topics (core):** step_result, status_changed, data_deletion, airlock_notification, scan_result (optional), plus system topics per storage account.

**Service Bus queues (airlock-specific, on same Premium namespace):** step_result, status_changed, scan_result, data_deletion, plus blob_created topic.

### Key Azure Services

| Service | Purpose | SKU |
|---|---|---|
| Azure Service Bus | Message queue for provisioning + airlock | **Premium** (session queues mandate this) |
| Cosmos DB SQL API | TRE state (resources, operations, templates, history, airlock requests) | Serverless (default) or provisioned |
| Cosmos DB MongoDB API | Porter bundle state (installation outputs) | Serverless |
| Azure Firewall | Egress control from all subnets | Standard (Basic for dev) |
| Application Gateway | Single external ingress, TLS termination | Standard_v2 (WAF_v2 optional) |
| Azure Functions | Airlock processor | Consumption Plan (App Service Plan possible) |
| App Service | TRE API, Guacamole per workspace | Linux container |
| VMSS | Resource Processor running Porter | Standard_B2s default |
| Container Registry | Porter bundle images + service images | Basic/Standard in mgmt RG |
| Key Vault | Secrets per TRE + per workspace | Standard |
| Log Analytics | Centralised logging | Per-GB pricing |
| AMPLS | Private Link for Azure Monitor | Per endpoint |
| EventGrid | Blob event routing for airlock | System topics (free) + custom topics |
| Azure Bastion | Secure admin access to VMs | Basic (can be Developer or omitted) |

---

## TRE API (api_app/)

**Technology:** Python 3.x, FastAPI, Pydantic v1, Azure Cosmos SDK (async), Azure Service Bus SDK (async), OpenTelemetry.

**Key routes:**
- `GET/POST/PATCH/DELETE /api/workspaces` — workspace CRUD
- `/api/workspaces/{id}/workspace-services` — service CRUD within workspace
- `/api/workspaces/{id}/workspace-services/{id}/user-resources` — user resources
- `/api/shared-services` — shared services (Nexus, Gitea, etc.)
- `/api/workspaces/{id}/requests` — airlock request lifecycle
- `/api/costs`, `/api/workspaces/{id}/costs` — cost reporting
- `/api/templates/*` — template registry

**Auth:** Microsoft Entra ID (formerly Azure AD), token validation via `msal`. Roles: TRE Admin, Workspace Owner, Workspace Researcher, Airlock Manager.

**State:** All state is in Cosmos DB containers:
- `Resources` — workspaces, workspace services, user resources, shared services
- `Operations` — multi-step operation tracking with pipeline steps
- `ResourceTemplates` — registered Porter bundle templates
- `ResourceHistory` — change history per resource
- `AirlockRequests` — airlock request state

**Repository pattern:** `BaseRepository` (db/repositories/base.py) wraps Cosmos SDK `ContainerProxy`. CRUD is via `query()`, `read_item_by_id()`, `save_item()`, `update_item()`, `delete_item()`.

**Deployment status listener:** Runs as a background thread (`DeploymentStatusUpdater`) using `asyncio`, polling the `deploymentstatus` SB queue for Porter results. On each step success, it may enqueue the next pipeline step. On final step success, it updates Cosmos with deployment status and any Porter outputs.

---

## Resource Processor (resource_processor/)

**Technology:** Python, Azure Service Bus SDK (async), Azure CLI, Porter CLI, Docker.

**Runs as:** Docker container on a VMSS. Multiple Python processes per instance (default 5). Each process independently polls `workspacequeue` for sessions.

**Processing loop:**
1. Connect to SB, call `get_queue_receiver(..., session_id=NEXT_AVAILABLE_SESSION)`
2. On session acquisition, read messages and call `invoke_porter_action()`
3. Send "in progress" status message to `deploymentstatus` queue
4. Build Porter command and execute via subprocess
5. Collect Porter outputs via `porter outputs list`
6. Send success/failure status message to `deploymentstatus` queue
7. Complete (or abandon on error) SB message

**Porter command construction** (helpers/commands.py):
```bash
az login --identity
az acr login --name <ACR>
porter credentials apply <credentials-file>
porter install --reference <ACR>/bundles/<name>:<version> \
  --param param1=value1 \
  --credential-set <cred_set>
```

Porter state (outputs) is stored in Cosmos MongoDB.

---

## Workspace Templates (templates/workspaces/)

Workspaces are Porter CNAB bundles. Each bundle is a Docker image stored in ACR. Key bundles:
- **base** — core workspace: resource group, VNet (spoke), Key Vault, storage, Entra ID app registration, App Service Plan, AMPLS, airlock module (optional)
- **unrestricted** — extends base for open-data workloads
- **airlock-import-review** — workspace for Airlock Managers to review import requests

Each base workspace Terraform creates: resource group, VNet + subnets + peering + NSGs + DNS zones, Key Vault, storage account, App Service Plan, Azure Monitor, optional airlock module, optional backup module.

---

## Workspace Services (templates/workspace_services/)

Each service is a Porter bundle deploying into an existing workspace. Available services:
- **guacamole** — Apache Guacamole RDP/SSH gateway (App Service + custom Docker image). Each instance has its own `azurewebsites.net` hostname and Entra ID OAuth2 callback URL.
- **azureml** — Azure ML workspace + compute
- **gitea** — Git server within workspace
- **mysql** — MySQL Flexible Server
- **azuresql** — Azure SQL
- **databricks** — Azure Databricks workspace
- **health-services** — FHIR/DICOM services
- **ohdsi** — OMOP/OHDSI analytical platform
- **openai** — Azure OpenAI service

Each workspace service deploys within the workspace VNet and uses private endpoints to restrict access.

---

## Shared Services (templates/shared_services/)

Shared services are available to all workspaces:
- **sonatype-nexus-vm** — Package mirror (PyPI, R-CRAN, apt, etc.) runs on a VM
- **gitea** — Source code mirror (GitHub etc.) runs as App Service
- **certs** — Let's Encrypt certificate management for Application Gateway
- **firewall** — Firewall rule management (updates AGW/Firewall rules)
- **admin-vm** — Jumpbox VM for admin tasks
- **airlock_notifier** — Logic App for airlock email notifications
- **cyclecloud** — Azure CycleCloud for HPC workloads
- **databricks-auth** — Databricks authentication helper

---

## Issue #4032 — Workspace Endpoint Proliferation

Each workspace service (e.g., Guacamole) deploys as its own Azure App Service with a unique `azurewebsites.net` hostname. Each requires:
- Its own Entra ID OAuth2 redirect URI registered at provisioning time
- Its own private endpoint within the workspace VNet
- Its own DNS zone record

These endpoints are **not** routed through the Application Gateway. They are accessed directly inside the VNet (researchers connect via Guacamole, which is itself accessed via… its direct azurewebsites hostname, accessed from within the network via private endpoint).

This means:
- You cannot put a single WAF in front of all workspace service endpoints
- Each workspace adds N more endpoints to manage
- AAD app registration redirect URIs proliferate

The AGW only routes `/api/*` (TRE API) and `/` (static UI). Workspace services sit behind private endpoints inside their VNets, not behind the AGW.

---

## Technology Complexity Inventory

| Layer | Technologies |
|---|---|
| Infrastructure | Terraform, Azure CLI, Porter (CNAB), Docker |
| Messaging | Azure Service Bus (Premium), Azure EventGrid |
| Databases | Cosmos DB SQL API, Cosmos DB MongoDB API |
| Compute | Azure App Service, Azure Functions, VMSS, Docker containers |
| Networking | VNet, NSG, UDR, Azure Firewall, Application Gateway, Bastion, Private Endpoints, Private DNS Zones, AMPLS |
| Auth | Microsoft Entra ID, OAuth2, MSAL |
| CI/CD | GitHub Actions, Porter bundles, ACR |
| Observability | Application Insights, Log Analytics, OpenTelemetry |
| Frontend | React, TypeScript, Vite |
| Backend | Python, FastAPI, Pydantic, asyncio |
| Storage | Azure Blob/File/Queue/Table Storage (many accounts) |

This is a large number of independently-moving parts. Operating a single TRE instance involves expertise across all these layers, which is why maintenance can be a full-time job.
