# AzureTRE — Clean Sheet Redesign

> Written 2026-06-07. This document answers: if you were starting over today, with the same security requirements but no legacy constraints, what would you build?
>
> The goal is a TRE that a small team can operate, that costs under $500/month at baseline, deploys in under 20 minutes, and breaks far less often.

---

## The Core Problem with the Current Design

AzureTRE is an accumulation of individually-reasonable decisions that together create something nobody can fully hold in their head. Each component was added to solve a real problem, but the total is a system that requires expertise across 10+ technology layers just to keep running. When something breaks — and at this level of component count, something always breaks — the diagnostic search space is enormous.

The current baseline cost (~$2,000/month before any workspace compute) is the financial symptom. The deeper problem is that the architecture uses enterprise-grade managed services for problems that do not require them. A TRE serving 5–50 researchers is not a hyperscale system. It is a relatively low-traffic application with strict network isolation requirements.

**The key insight:** the security and isolation requirements of a TRE are real and non-negotiable. The _infrastructure complexity_ used to implement them is a choice, and most of it can be dramatically simplified.

---

## What a TRE Must Do (Requirements)

Stripping back to essentials:

1. **Network isolation** — researchers cannot exfiltrate data, all egress is explicitly approved
2. **Self-service** — workspaces and tooling provisioned without IT involvement
3. **Airlock** — controlled, human-approved data import/export with audit trail
4. **Authentication and authorisation** — who can access what workspace/dataset
5. **Research tooling** — virtual desktops, Jupyter, R, data science platforms
6. **Audit** — who did what and when

Everything else is implementation detail.

---

## The Clean Sheet Architecture

### One-Line Summary

> One PostgreSQL instance, one API, one Terraform runner, one ingress, one Guacamole, one monitoring workspace. No Service Bus, no Cosmos DB, no Porter, no VMSS, no Azure Firewall.

### Diagram

```
Internet
  │
  ▼
Application Gateway Standard_v2
  ├── /api/*              → TRE API (App Service)
  ├── /ui/*               → Static React SPA (Storage Account, CDN)
  └── /ws/{workspace_id}/* → Guacamole (single shared App Service)
       │
       └── proxies RDP/SSH → VMs inside workspace VNets

Core VNet
  ├── api-subnet           TRE API (VNet-integrated App Service)
  ├── guacamole-subnet     Guacamole (single App Service, VNet-integrated)
  ├── proxy-subnet         Squid egress proxy (Standard_B2s VM)
  └── shared-subnet        Airlock storage, shared services

  PostgreSQL Flexible Server (private endpoint in api-subnet)
  ├── resources            workspace + service state
  ├── operations           provisioning operation tracking
  ├── queue                provisioning job queue (replaces Service Bus Premium)
  ├── airlock_requests     airlock request state + audit trail
  └── templates            registered workspace/service templates

  Azure Storage (single account, multiple containers)
  └── airlock-{workspace_id}-{direction}   per-workspace airlock containers

Container App Jobs (provisioning runner, replaces VMSS + Porter)
  └── triggered by queue polling
  └── runs Terraform directly → writes outputs to PostgreSQL

Workspace VNets (spokes, one per workspace)
  ├── peered to Core VNet
  ├── VMs / AzureML / etc.
  └── NSGs restricting all egress to Core proxy-subnet
```

---

## Components and Rationale

### 1. PostgreSQL Flexible Server — the universal foundation

**Replaces:** Azure Service Bus Premium, Cosmos DB SQL, Cosmos DB MongoDB

**Why:** All three existing services are solving simple problems (queued jobs, document state, document state) with expensive specialised tools. PostgreSQL handles all three with a single B1ms instance at ~$15/month.

- **Queue:** `FOR UPDATE SKIP LOCKED` gives exactly the session-queue semantics that forced Service Bus Premium. One message at a time per resource, concurrent across different resources, lock expiry for crashed workers. This is a solved problem.
- **State store:** The existing Cosmos DB data model is flat JSON documents queried by ID or type. This is JSONB in PostgreSQL — simpler, faster for developers who know SQL, and trivially backed up.
- **Porter state:** Porter's MongoDB account exists solely to store bundle installation outputs. These are key-value pairs. Three columns in a `resource_outputs` table replaces it entirely.

**Cost:** ~$15/month vs ~$700/month for Service Bus Premium + two Cosmos DB accounts.

**Operational benefit:** One database. One backup policy. One connection string. Queryable with standard SQL tools. No Cosmos SDK quirks, no partition key design, no RU budgeting.

### 2. Squid Proxy — egress filtering

**Replaces:** Azure Firewall Standard (~$912/month)

**Why:** Azure Firewall's only job in AzureTRE is FQDN-based egress filtering — allowing researchers' VMs to reach `pypi.org`, `*.azurecr.io`, `apt.ubuntu.com`, etc., and nothing else. Squid on a Standard_B2s VM (~$35/month) does exactly this. It has been the standard enterprise egress proxy for 25 years. It supports HTTPS interception, ACL-based FQDN filtering, and detailed access logs.

The architecture remains identical: all subnets have a UDR sending 0.0.0.0/0 to the proxy VM's IP. The proxy applies the allowlist. Traffic not matching the allowlist is blocked.

For workspaces that need internet access (unrestricted workspaces), the proxy allowlist for that workspace's subnet is permissive. For restricted workspaces, the allowlist is tight.

**Cost:** ~$35/month vs ~$912/month. Saving: ~$877/month.

**Trade-off:** Not a managed Azure service. Updates to the Squid VM are your responsibility. The allowlist is maintained as a config file (or pulled from the TRE API). This is real operational work, but it is simple and well-understood operational work.

**Alternative for maximum simplicity (dev/test):** NSGs only. No FQDN filtering, just service tags (`AzureContainerRegistry`, `Storage`, `AzureActiveDirectory`, etc.). Free.

### 3. Container App Jobs — provisioning runner

**Replaces:** VMSS + Porter + Docker-in-Docker + Cosmos MongoDB + ACR bundle images

**Why:** The Resource Processor on VMSS is a persistent compute node running 24/7 waiting for work. It runs Porter, which wraps Terraform in a Docker container specification (CNAB). Porter adds a packaging model, state management, and parameter handling — all of which are legitimate features, but all of which can be achieved more simply.

**Clean-sheet model:**
- Workspace and service templates are **plain Terraform modules** in a monorepo. No Docker images, no ACR push, no Porter spec.
- The TRE API inserts a row into the `queue` table when a workspace operation is requested.
- An Azure Container App Job (or a simple polling process in the API itself) picks up the job, pulls the Terraform module, runs `terraform apply`, writes outputs back to the `resources` table.
- Terraform remote state lives in an Azure Storage Account blob (this is already the Azure standard).

**Cost:**
- Container App Jobs: ~$0.10–0.50 per provisioning run (only pay when running). No idle cost.
- vs VMSS: ~$35/month always-on.

**Deployment time:** A Container App Job spins up in ~10 seconds and runs Terraform directly. No Docker pull of a Porter image, no Porter credential setup, no MongoDB write. A workspace deployment that currently takes 20 minutes could take 10.

**Biggest benefit:** Developers can run `terraform apply` locally on any workspace module to test changes. No Porter toolchain, no ACR push, no VMSS restart. The testing feedback loop shrinks from 20+ minutes to 2–3 minutes.

**Trade-off:** You lose Porter's immutable versioned bundle model. Versioning is now managed via Git tags on the Terraform modules. This is how most Terraform projects manage versioning anyway.

### 4. Single Shared Guacamole — one ingress for all workspace desktops

**Replaces:** One App Service + App Service Plan + private endpoint + Entra ID OAuth2 app registration per workspace service

**Why this is the key simplification for issue #4032:** The current model deploys a separate Guacamole instance (App Service + Plan) per workspace, each with its own OAuth2 redirect URI. This means N workspaces × M services = N×M endpoints, none of which are reachable through the Application Gateway.

Apache Guacamole is a connection broker. It is designed to serve many users connecting to many different backend VMs — this is its core value proposition. A single Guacamole instance can serve all workspaces.

**Architecture:**
```
Browser → AGW → /ws/{workspace_id}/* → Guacamole (single App Service)
                                         │
                                         ├── workspace-A VMs (via VNet peering)
                                         ├── workspace-B VMs (via VNet peering)
                                         └── workspace-C VMs (via VNet peering)
```

Guacamole's own user/group model maps to Entra ID groups via OIDC. A researcher in workspace-A can only see connections for workspace-A VMs (enforced by Guacamole connection group permissions, seeded at workspace provisioning time).

**One OAuth2 redirect URI:** `https://mytre.example.com/ws/oauth2/callback`. Fixed. Never changes. No registration at provisioning time.

**Benefits:**
- Application Gateway routes all traffic (AGW WAF covers everything)
- Single `*.mytre.example.com` wildcard cert
- No per-workspace App Service Plans for Guacamole
- No per-workspace private DNS entries for Guacamole
- Entra ID app registration is set up once at TRE install time

**The workspace VNet peering already exists** for other reasons (Cosmos private endpoint, Key Vault). The Guacamole subnet just needs access to VM subnets in workspace VNets, which the existing peering + NSG model already provides.

### 5. Simplified Airlock

**Replaces:** 10 storage accounts + EventGrid custom topics + Service Bus queues + Azure Functions (complex multi-trigger app)

**Why:** The Airlock concept is sound and must be kept. The implementation is overbuilt for the actual traffic volume (tens of files per day).

**Clean-sheet model:**
- **2 shared storage accounts** (not 10 per TRE + 5 per workspace): one for inbound staging, one for outbound staging. Workspace isolation enforced by container-level RBAC (SAS tokens scoped to the workspace's container).
- **Azure Functions with Blob triggers** (not EventGrid → SB → Functions chain): Azure Functions can trigger directly on blob container events. No EventGrid custom topics, no Service Bus queues for airlock.
- **Airlock state in PostgreSQL** (not a separate data model): The `airlock_requests` table in the same PostgreSQL instance tracks request state. No separate container.

The data flow becomes:
```
Researcher uploads to inbound/{workspace_id}/{request_id}/file
  → Blob trigger → Function sets status = SUBMITTED
  → (optional) Defender for Storage scan runs automatically (built-in)
  → Airlock Manager approves via TRE API
  → API updates status = APPROVED, moves blob to workspace's inbound container
  → Researcher sees file in workspace
```

No EventGrid wiring, no SB queues, no multi-account routing. The Function is a simple blob-triggered function that updates a PostgreSQL row.

**Malware scanning:** Azure Defender for Storage now has built-in malware scanning (no separate scan result queue needed). Enable it on the staging account and subscribe to the scan completion event via a simple Event Grid system topic → Function trigger.

### 6. Consolidated Monitoring

**Replaces:** One Log Analytics workspace + App Insights per workspace (and per workspace service)

**Why:** The per-workspace Log Analytics model exists for data isolation — you don't want workspace A's logs visible to workspace B's researcher. But researchers don't have access to Log Analytics at all. Only TRE admins do. There is no isolation requirement for monitoring data.

**Clean-sheet model:** One Log Analytics workspace for the entire TRE. All resources log to it. Workspace tag (`workspace_id`) on every log entry for filtering. One App Insights instance for the TRE API.

**Cost saving:** ~$20–50/workspace/month in ingestion, plus eliminates AMPLS (Azure Monitor Private Link Scope) per workspace (currently ~$30/month per AMPLS endpoint).

---

## Technology Stack (Clean Sheet)

| Layer | Current | Clean Sheet |
|-------|---------|-------------|
| Infrastructure | Terraform + Porter (CNAB) + Docker | Terraform modules (plain) |
| Provisioning runner | VMSS + Porter + Docker-in-Docker | Container App Jobs |
| Bundle state | Cosmos DB MongoDB | PostgreSQL `resource_outputs` table |
| TRE state | Cosmos DB SQL | PostgreSQL `resources` table |
| Job queue | Service Bus Premium | PostgreSQL `queue` table |
| Airlock events | SB queues + EventGrid custom topics | Blob triggers → Azure Functions |
| Airlock state | Cosmos DB SQL | PostgreSQL `airlock_requests` table |
| Airlock storage | 10× dedicated storage accounts | 2× shared accounts + containers |
| Egress filtering | Azure Firewall Standard | Squid proxy VM (Standard_B2s) |
| Workspace desktop | Guacamole per-workspace App Service | Single shared Guacamole App Service |
| Monitoring | Log Analytics + AMPLS per workspace | Single Log Analytics workspace |
| Ingress | Application Gateway Standard_v2 | Application Gateway Standard_v2 (unchanged) |
| Auth | Entra ID + MSAL | Entra ID + MSAL (unchanged) |
| API | FastAPI + Python | FastAPI + Python (unchanged) |
| Frontend | React + TypeScript + Vite | React + TypeScript + Vite (unchanged) |
| Networking | Hub-spoke VNet, NSG, UDR | Hub-spoke VNet, NSG, UDR (unchanged) |

**Technologies eliminated entirely:** Azure Service Bus, Azure Cosmos DB (both accounts), Porter/CNAB, Docker-in-Docker, Azure Bastion (optional), per-workspace App Service Plans for Guacamole, EventGrid custom topics for airlock, Cosmos MongoDB.

**Technologies added:** Squid proxy VM (very simple), PostgreSQL Flexible Server.

**Net change:** 5 services eliminated, 2 added. Net simplification is substantial.

---

## Cost Comparison

| Component | Current | Clean Sheet |
|-----------|---------|-------------|
| Azure Firewall Standard | ~$912/month | → Squid VM ~$35/month |
| Service Bus Premium | ~$668/month | → Eliminated ($0) |
| Cosmos DB SQL | ~$15/month | → Eliminated ($0) |
| Cosmos DB MongoDB | ~$15/month | → Eliminated ($0) |
| PostgreSQL B1ms | $0 | → +$15/month |
| VMSS (Resource Processor) | ~$35/month | → ACI/Container App Jobs ~$5/month variable |
| App Service Plans (Guacamole, per workspace) | ~$120+/workspace | → ~$30/month (one shared) |
| Log Analytics / AMPLS (per workspace) | ~$50–200/workspace | → ~$30/month (one shared) |
| Storage accounts (airlock, per workspace) | ~$10/workspace | → ~$5/month (shared) |
| **Baseline total (no workspaces)** | **~$2,000/month** | **~$400/month** |
| **Annual baseline saving** | — | **~$19,000/year** |

Per-workspace cost drops from ~$300–500/month to ~$50–100/month (VNet, Key Vault, storage, VMs remain per-workspace — those are real isolation costs).

---

## Deployment Time

**Current:**
- Initial TRE deployment: 45–90 minutes (full Terraform + Porter bundle registration)
- New workspace: 15–25 minutes (Porter bundle → Terraform)
- New workspace service: 10–20 minutes (Porter bundle → Terraform)
- Developer test cycle: 20+ minutes (push to ACR, trigger Porter, wait)

**Clean sheet:**
- Initial TRE deployment: 15–25 minutes (less infra = less Terraform graph)
- New workspace: 8–12 minutes (Terraform module, no Porter overhead)
- New workspace service: 3–8 minutes (simpler resources, no Guacamole App Service to deploy)
- Developer test cycle: 2–5 minutes (run Terraform locally against a dev subscription)

The elimination of Porter's build-push-pull-run pipeline is the biggest deployment time improvement. Running `terraform apply` directly is faster and its failure modes are far easier to diagnose.

---

## Ease of Use

**For TRE operators (admins):**
- One database to inspect and query (PostgreSQL, standard tools work: psql, DBeaver, pgAdmin)
- Terraform modules readable as plain `.tf` files — no Porter spec layer
- Logs in one Log Analytics workspace — one query covers everything
- Workspace provisioning failures show Terraform output directly, not buried in Porter logs on a VMSS

**For researchers:**
- Single URL for all workspace desktops: `https://mytre.example.com/ws/{workspace_id}/`
- No confusion about multiple hostnames, no different URLs per workspace service
- Airlock experience unchanged from researcher perspective

**For developers extending the platform:**
- Adding a new workspace service template = write a Terraform module + register it in the `templates` table
- No ACR push, no Porter spec, no CNAB tooling to install
- Local testing with `terraform apply` against a scratch subscription in minutes

---

## Ease of Maintenance

**Current maintenance burden:**
- Porter upgrades affect all bundles
- Service Bus session lease renewals, dead-letter queue monitoring
- Cosmos DB index management, RU throttling investigation
- VMSS image updates, Docker daemon management
- ACR image cleanup, storage costs for bundle images
- Multiple independent Terraform states to manage
- Airlock EventGrid → SB → Functions wiring breaks when any hop fails

**Clean sheet maintenance:**
- PostgreSQL: apply minor version updates (automated on Flexible Server). Monitor `pg_stat_activity` for stuck locks.
- Squid: update the FQDN allowlist when new packages are needed. Weekly `apt upgrade`. Logs in `/var/log/squid/access.log` (also shipped to Log Analytics).
- Container App Jobs: update the base image (just a standard Terraform Docker image). No persistent state.
- Terraform modules: standard Terraform maintenance. Breaking changes visible in `terraform plan` output.
- Airlock: Azure Functions + Blob trigger. Single, simple function per event type. Failure is visible in Function App logs.

**The acid test:** a single junior developer who knows Terraform and Python should be able to operate and extend a clean-sheet TRE. The current system requires simultaneous expertise in Porter, CNAB, Cosmos DB, Service Bus sessions, Azure Firewall policy, EventGrid routing, and Docker-in-Docker. That is not a junior developer profile.

---

## What to Keep Unchanged

Not everything needs to change. These parts of the current design are sound:

- **Hub-spoke VNet model** — correct for workspace isolation, keep it
- **NSGs on all subnets** — keep and strengthen as the primary network control
- **Private endpoints for all PaaS** — keep (PostgreSQL, Key Vault, Storage all via private DNS)
- **Entra ID authentication throughout** — keep, it works well
- **TRE API (FastAPI)** — keep the API surface, just swap the data layer
- **React frontend** — keep
- **Per-workspace Key Vault** — keep (real isolation requirement)
- **Per-workspace VNet and Resource Group** — keep (real isolation requirement)
- **Application Gateway as single external ingress** — keep
- **Airlock concept and approval flow** — keep (it's the core security control)
- **Log Analytics as the observability backend** — keep, just consolidate to one

---

## Migration Path (if not starting clean)

Greenfield is much easier, but for existing deployments the pragmatic order is:

1. **Switch Azure Firewall to Basic SKU** — zero code change, set `firewall_sku = "Basic"`. Saves ~$600/month. Do this today.
2. **Add PostgreSQL** — deploy alongside existing Cosmos + SB. Run both in parallel.
3. **Migrate TRE state** — swap `BaseRepository` to use `asyncpg` + PostgreSQL. Existing data migrated by a one-time script.
4. **Replace Service Bus provisioning queue** — swap `runner.py` to poll PostgreSQL queue. Keep SB for airlock until step 5.
5. **Migrate Airlock to blob triggers** — swap EventGrid/SB/Functions chain for direct blob-triggered Functions.
6. **Consolidate storage accounts** — merge per-workspace airlock accounts into shared accounts with container-level RBAC.
7. **Deploy shared Guacamole** — new workspaces use shared Guacamole; old workspaces migrate on next reprovisioning.
8. **Retire Cosmos DB + Service Bus Premium** — remove once all data migrated and new queues live.
9. **Convert Porter bundles to plain Terraform modules** — largest effort, do workspace-by-workspace. Old Porter bundles continue working until replaced.
10. **Remove VMSS** — once all workspaces use Container App Jobs for provisioning.

Steps 1–5 can be done in 6–8 weeks with one developer. Steps 6–10 are a 3–6 month project.

---

## What This Design Gives Up

Honest trade-offs:

- **Porter's immutable versioning** — addressed by Git tags on Terraform modules, but requires discipline
- **Azure Firewall's managed rule sets and threat intelligence** — Squid does not have built-in threat feeds; can be compensated with Defender for Cloud
- **Azure Firewall's availability guarantee** — a Squid VM is a single point of failure for egress; mitigate with a pair in availability zones if needed (~$70/month instead of ~$35)
- **Service Bus's durability guarantees** — PostgreSQL queue is durable but requires you to manage backups; Azure DB for PostgreSQL Flexible Server has automated backups built in
- **Cosmos DB's auto-scale global distribution** — irrelevant at TRE scale; the clean sheet is deliberately single-region

None of these trade-offs are blocking for a TRE serving 5–100 researchers in a single Azure region. They would matter for a global, multi-region, high-availability deployment — which is not the common case.

---

## Summary

The current AzureTRE is a well-intentioned accumulation of enterprise Azure services applied to a medium-complexity problem. The clean sheet design is not clever — it is deliberately boring. PostgreSQL, Squid, Terraform, and Container Apps are technologies that any competent cloud developer can operate, debug, and extend without specialised training.

The result:

| Metric | Current | Clean Sheet |
|--------|---------|-------------|
| Baseline cost | ~$2,000/month | ~$400/month |
| Distinct managed services | 15+ | 7 |
| Technologies requiring specialist knowledge | 10+ | 4 |
| Initial deployment time | 45–90 min | 15–25 min |
| Workspace provisioning time | 15–25 min | 8–12 min |
| Developer feedback loop | 20+ min | 2–5 min |
| Storage accounts per workspace | 5 | 0 (shared) |
| App Service Plans per workspace | 1–2 | 0 (shared) |
| OAuth2 registrations to maintain | 1 per workspace service | 1 total |

The security properties — network isolation, egress control, airlock approval, Entra ID authentication — are fully preserved. The complexity that was added to support enterprise-scale is removed.

---

## How Workspace Deployment Works Without Porter

### Does the Resource Processor concept survive?

Yes. The _concept_ survives intact: there is still a background component that picks up provisioning jobs and executes infrastructure changes. What changes is everything underneath — it becomes dramatically simpler.

Current stack:

```
Resource Processor (VMSS, persistent, always running)
  └── Python process (5 per instance)
       └── polls Service Bus session queue
            └── builds Porter command
                 └── runs Docker container (Porter image from ACR)
                      └── Porter mounts credentials, applies CNAB spec
                           └── runs Terraform inside the container
                                └── writes state to Cosmos MongoDB
```

Clean sheet stack:

```
Provisioning Runner (Container App, 1–3 replicas)
  └── Python process
       └── polls PostgreSQL queue (FOR UPDATE SKIP LOCKED)
            └── clones/reads Terraform module
                 └── runs terraform apply directly
                      └── writes outputs to PostgreSQL
```

Six layers become two. Everything in the middle was Porter's machinery.

---

### The Provisioning Runner in detail

The runner is a long-running Container App with a configurable number of replicas (default: 2). Each replica independently polls the `queue` table. The `FOR UPDATE SKIP LOCKED` pattern ensures that:

- Only one replica processes a given workspace at a time (session isolation — same guarantee Porter + SB Premium was providing)
- Multiple workspaces are processed concurrently across replicas
- A crashed replica releases its lock after `lock_expires_at` passes

The container image is simple:

```dockerfile
FROM hashicorp/terraform:1.9
RUN apt-get install -y azure-cli python3 python3-pip
COPY runner/ /app/
COPY workspace_templates/ /app/workspace_templates/
ENTRYPOINT ["python3", "/app/runner.py"]
```

That is it. No Porter CLI, no Docker daemon, no CNAB tooling. The image is built once and pushed to ACR. It changes only when Terraform is upgraded or the runner logic changes.

---

### The Queue Schema

```sql
CREATE TABLE provisioning_queue (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    resource_id     UUID NOT NULL,
    operation_id    UUID NOT NULL,
    action          TEXT NOT NULL,      -- 'install', 'upgrade', 'uninstall'
    template_name   TEXT NOT NULL,      -- e.g. 'workspace_base', 'guacamole'
    template_version TEXT NOT NULL,     -- e.g. '1.4.2' (git tag)
    parameters      JSONB NOT NULL,     -- workspace params (name, size, etc.)
    status          TEXT DEFAULT 'pending',  -- pending → processing → succeeded/failed
    created_at      TIMESTAMPTZ DEFAULT NOW(),
    updated_at      TIMESTAMPTZ DEFAULT NOW(),
    lock_expires_at TIMESTAMPTZ,
    error_message   TEXT,
    outputs         JSONB
);

CREATE INDEX ON provisioning_queue (status, resource_id);
CREATE INDEX ON provisioning_queue (resource_id, status);
```

The TRE API inserts a row here instead of sending a Service Bus message. The runner reads from here instead of listening on a SB session queue. The concepts are identical; the mechanism is far simpler.

---

### End-to-End: Deploying a Workspace

**Step 1: User requests a workspace via the TRE API**

```
POST /api/workspaces
{
  "displayName": "Cardiology Research",
  "templateName": "workspace_base",
  "templateVersion": "1.4.2",
  "properties": {
    "address_space": "10.1.0.0/24",
    "enable_airlock": true
  }
}
```

**Step 2: API creates records in PostgreSQL**

```python
# api_app/api/routes/workspaces.py
workspace = Workspace(id=uuid4(), status="not_deployed", ...)
await repo.save(workspace)

operation = Operation(id=uuid4(), workspace_id=workspace.id, action="install", ...)
await repo.save(operation)

await queue.enqueue(
    resource_id=workspace.id,
    operation_id=operation.id,
    action="install",
    template_name="workspace_base",
    template_version="1.4.2",
    parameters={...}
)
```

No Service Bus SDK. No session ID construction. Two database writes.

**Step 3: Runner picks up the job**

```python
# runner/runner.py  — runs in the Container App

async def poll_loop():
    while True:
        job = await db.fetch_one("""
            WITH locked AS (
              SELECT id FROM provisioning_queue
              WHERE status = 'pending'
                AND resource_id NOT IN (
                  SELECT DISTINCT resource_id FROM provisioning_queue
                  WHERE status = 'processing'
                  AND lock_expires_at > NOW()
                )
              ORDER BY created_at
              FOR UPDATE SKIP LOCKED
              LIMIT 1
            )
            UPDATE provisioning_queue
            SET status = 'processing',
                lock_expires_at = NOW() + INTERVAL '2 hours',
                updated_at = NOW()
            WHERE id = (SELECT id FROM locked)
            RETURNING *
        """)

        if job:
            await process_job(job)
        else:
            await asyncio.sleep(5)
```

**Step 4: Runner executes Terraform**

```python
async def process_job(job):
    module_path = f"/app/workspace_templates/{job.template_name}"
    workspace_dir = f"/tmp/workspaces/{job.resource_id}"

    # Write tfvars from job parameters
    write_tfvars(workspace_dir, job.parameters)

    # Configure Terraform backend (Azure Storage, per-workspace state file)
    backend_config = {
        "resource_group_name": TRE_CORE_RG,
        "storage_account_name": TRE_STATE_STORAGE,
        "container_name":       "tfstate",
        "key":                  f"workspaces/{job.resource_id}.tfstate"
    }

    result = await run_terraform(
        module_path=module_path,
        working_dir=workspace_dir,
        action=job.action,   # 'apply' or 'destroy'
        backend_config=backend_config
    )

    if result.returncode == 0:
        outputs = parse_terraform_outputs(result.stdout)
        await db.execute("""
            UPDATE provisioning_queue
            SET status = 'succeeded', outputs = $1, updated_at = NOW()
            WHERE id = $2
        """, json.dumps(outputs), job.id)

        # Also write outputs to resources table for the API to read
        await db.execute("""
            UPDATE resources
            SET outputs = $1, status = 'deployed', updated_at = NOW()
            WHERE id = $2
        """, json.dumps(outputs), job.resource_id)
    else:
        await db.execute("""
            UPDATE provisioning_queue
            SET status = 'failed', error_message = $1, updated_at = NOW()
            WHERE id = $2
        """, result.stderr, job.id)
```

**Step 5: API surfaces status back to the user**

The TRE API's existing polling mechanism (currently the Service Bus `DeploymentStatusUpdater` background thread) is replaced by a simple query:

```python
# api_app/api/routes/workspaces.py
@router.get("/api/workspaces/{workspace_id}")
async def get_workspace(workspace_id: UUID):
    workspace = await resources_repo.get(workspace_id)
    latest_op = await operations_repo.get_latest(workspace_id)
    return WorkspaceResponse(workspace=workspace, operation=latest_op)
```

No background thread. No SB polling. The status is always current in PostgreSQL because the runner writes directly to it.

---

### What a Workspace Template Looks Like

A workspace template is a plain Terraform module — a directory of `.tf` files. No Porter spec, no `bundle.json`, no `mixins` section.

```
workspace_templates/
├── workspace_base/
│   ├── main.tf           # module composition
│   ├── variables.tf      # parameters (address_space, enable_airlock, etc.)
│   ├── outputs.tf        # what the runner captures (connection_uri, etc.)
│   ├── network.tf        # VNet, subnets, peering, NSGs, UDRs
│   ├── keyvault.tf       # workspace Key Vault
│   ├── storage.tf        # workspace storage account
│   └── entra.tf          # Entra ID group for workspace members
│
├── workspace_services/
│   ├── vm_windows/
│   │   ├── main.tf
│   │   ├── variables.tf  # workspace_id, vm_size, image_sku
│   │   └── outputs.tf    # vm_ip, guacamole_connection_id
│   │
│   ├── azureml/
│   │   ├── main.tf
│   │   └── ...
│   │
│   └── mysql/
│       └── ...
│
└── shared_services/
    ├── nexus/
    └── gitea/
```

To add a new workspace service, a developer:
1. Creates a new directory under `workspace_services/`
2. Writes standard Terraform (the same Terraform they would write for any Azure resource)
3. Registers the template in the `templates` table (a single API call or a seed script)
4. That's it

No `porter build`, no `porter push`, no ACR image, no CNAB invocation image, no mixins to configure. The template is immediately testable with `terraform apply -var-file=dev.tfvars`.

---

### Terraform State Management

Each workspace and workspace service has its own Terraform state file in Azure Blob Storage:

```
tfstate container in TRE state storage account:
├── workspaces/{workspace_id}.tfstate
├── workspace_services/{workspace_id}/{service_id}.tfstate
└── shared_services/{service_id}.tfstate
```

This is the standard Azure Terraform remote state pattern. The runner passes the backend configuration as CLI arguments at runtime — no hardcoded backend in the module files, making modules locally runnable without the TRE state account.

State locking is handled by the Azure Storage backend's blob lease mechanism (built-in). No additional locking infrastructure needed.

**Comparison to current model:** Porter stores state (installation outputs) in Cosmos DB MongoDB, but Terraform state is _also_ stored separately (in the VMSS Porter home directory or a mounted volume — this is a known pain point). The clean sheet model has one state location per resource: the `.tfstate` blob. Outputs are captured from `terraform output -json` after apply and written to the `resources` table.

---

### Versioning Without Porter

Porter's versioned bundle model (`bundle.json` specifies a version, the ACR tag is immutable) is replaced by Git tags on the Terraform modules.

The `templates` table records:

```sql
INSERT INTO templates (name, version, description, parameters_schema)
VALUES (
  'workspace_base',
  '1.4.2',
  'Standard restricted workspace',
  '{"type": "object", "properties": {"address_space": {"type": "string"}, ...}}'
);
```

The runner checks out the tagged version of the modules repo at provisioning time:

```python
# At startup, or per-job if doing dynamic versioning:
subprocess.run(["git", "fetch", "--tags"])
subprocess.run(["git", "checkout", f"templates/{job.template_name}/v{job.template_version}"])
```

Alternatively — and simpler for most deployments — the runner image is built at release time with the template code baked in. A new release of the runner image = new versions of all templates. The version in the `templates` table matches the runner image tag. This is less flexible but eliminates the git-at-runtime complexity.

The pragmatic recommendation: bake templates into the runner image for production deployments. Use git checkout for development and testing where you want to test a template change without rebuilding the image.

---

### Deploying a Workspace Service

Workspace services follow exactly the same pattern. When a user requests a Windows VM service in their workspace:

1. API inserts into `provisioning_queue` with `template_name = 'vm_windows'`, `parameters = {workspace_id: ..., vm_size: "Standard_D4s_v3", ...}`
2. Runner picks it up, runs `terraform apply` for `workspace_services/vm_windows/`
3. Terraform creates the VM inside the existing workspace VNet, creates a Guacamole connection record in the shared Guacamole database pointing to the VM's private IP
4. Runner writes outputs (including the Guacamole connection ID) back to PostgreSQL
5. User navigates to `https://mytre.example.com/ws/{workspace_id}/` and sees their new VM connection

Step 3 is the key: the workspace service Terraform module writes directly to the shared Guacamole database to register the connection. No separate App Service per workspace service. No new OAuth2 redirect URI. The VM's RDP/SSH is proxied through the existing shared Guacamole instance.

---

### Error Handling and Retries

**Terraform failure:** The runner captures `terraform apply` stderr, writes it to `error_message` in the queue table, and sets status to `failed`. The operation is visible in the TRE UI with the error message. The user (or admin) can re-trigger the operation via the API — the runner will run `terraform apply` again (Terraform is idempotent: if some resources were created, it will complete the partial deployment).

**Runner crash mid-provisioning:** The `lock_expires_at` timestamp (default: 2 hours, longer than any expected deployment) means the job remains in `processing` until the lock expires, then it becomes re-claimable. A background process in the API checks for expired locks and marks them `failed` with a `"Runner lost lock"` message, triggering an alert.

**Stuck Terraform:** The runner sets a subprocess timeout (e.g., 90 minutes). If Terraform hangs (rare but happens with Azure API issues), the subprocess is killed, the job is marked `failed`. The Terraform state is not corrupted by a killed apply — the next run will reconcile.

**Comparison to current:** Porter failures require inspecting logs on the VMSS via Bastion, then checking the Service Bus dead-letter queue, then checking Cosmos DB for partial state. The clean sheet: one row in the `provisioning_queue` table with `status = 'failed'` and `error_message = '<terraform stderr>'`. A developer can diagnose without leaving their SQL client.
