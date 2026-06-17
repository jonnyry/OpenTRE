# AzureTRE — Cost Savings, Simplification, and Strategic Suggestions

> Document prepared 2026-06-07. Covers: cost reduction, component simplification, fixing issue #4032 (endpoint proliferation), and radical re-architecture options.
>
> The baseline cost of a running TRE instance (~$25,000/year before any workspace compute or data) is the central problem. The two biggest fixed costs are Azure Firewall (~$912/month) and Azure Service Bus Premium (~$668/month). Together they account for roughly $19,000/year of the baseline.

---

## 1. Remove Azure Service Bus — Replace with a Database Queue

**Potential saving: ~$668/month (~$8,000/year)**

### Why the Premium SKU is mandatory today

Both provisioning queues (`workspacequeue`, `deploymentstatus`) are created with `requires_session = true`:

```hcl
# core/terraform/servicebus.tf
resource "azurerm_servicebus_queue" "workspacequeue" {
  requires_session = true  # session_id = resource_id
}
resource "azurerm_servicebus_queue" "service_bus_deployment_status_update_queue" {
  requires_session = true  # session_id = operation_id
}
```

Sessions are a **Premium-only feature**. They serve one critical purpose: ensuring that operations on the **same resource are processed serially** (you cannot concurrently install and upgrade the same workspace). Multiple resources can still be processed concurrently — each resource is its own session.

The Airlock queues (step_result, status_changed, scan_result, data_deletion) do **not** use sessions and could run on Basic/Standard SB, but they cannot be separated from the Premium namespace without a second namespace.

### Why a database queue is sufficient

With a maximum of ~1,000 messages/day:
- Throughput: ~0.7 messages/second peak. Basic queue polling works fine.
- Latency: minutes are acceptable (provisioning takes 5–30 minutes anyway).
- Ordering: needed per-resource, not globally.
- At-least-once delivery: required.

**PostgreSQL `FOR UPDATE SKIP LOCKED`** gives you session-queue semantics natively:

```sql
-- Queue schema
CREATE TABLE deployment_queue (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    resource_id UUID NOT NULL,
    operation_id UUID NOT NULL,
    step_id     TEXT NOT NULL,
    action      TEXT NOT NULL,
    payload     JSONB NOT NULL,
    status      TEXT DEFAULT 'pending',  -- pending, processing, done, failed
    created_at  TIMESTAMPTZ DEFAULT NOW(),
    updated_at  TIMESTAMPTZ DEFAULT NOW(),
    lock_expires_at TIMESTAMPTZ
);

CREATE INDEX ON deployment_queue (status, resource_id);

-- Dequeue one message whose resource_id isn't already being processed
WITH locked AS (
  SELECT id FROM deployment_queue
  WHERE status = 'pending'
    AND resource_id NOT IN (
      SELECT DISTINCT resource_id FROM deployment_queue
      WHERE status = 'processing'
        AND lock_expires_at > NOW()
    )
  ORDER BY created_at
  FOR UPDATE SKIP LOCKED
  LIMIT 1
)
UPDATE deployment_queue
SET status = 'processing', lock_expires_at = NOW() + INTERVAL '1 hour'
WHERE id = (SELECT id FROM locked)
RETURNING *;
```

This exactly replicates session-queue semantics:
- One message at a time per `resource_id` (session isolation)
- Multiple `resource_id`s processed concurrently (competing consumers)
- Lock expiry handles crashed workers (analogous to SB lock renewal)
- `SKIP LOCKED` prevents contention between RP worker processes

### What to use for the database

**Azure Database for PostgreSQL Flexible Server (Burstable B1ms):**
- Cost: ~$12–15/month (vs $668/month for SB Premium)
- Can also serve as the TRE state store (replacing Cosmos DB — see section 2)
- Already within the existing VNet private endpoint model

**Azure SQL Basic/S0:**
- Cost: ~$5–15/month
- Also supports `UPDLOCK + READPAST` which gives equivalent semantics

### What else uses Service Bus

The Airlock queues (4 queues + 1 topic) are on the same Premium namespace. These are driven by EventGrid and Azure Functions. Options:

1. **Keep a Standard Service Bus for Airlock only** — Standard SB supports topics/subscriptions and has no session requirement. Cost: ~$10/month. This alone saves $658/month vs Premium.
2. **Replace Airlock queues with Azure Storage Queues** — Free for this volume, supported natively by Azure Functions triggers. The EventGrid → Storage Queue integration is a standard pattern.
3. **Replace Airlock queues with HTTP polling** — Azure Functions poll storage containers directly. Given that Airlock processes at most tens of files/day, this is simpler.

### Implementation effort

Medium. The changes required:
- New Terraform: PostgreSQL Flexible Server + queue table (or Azure SQL)
- New `api_app/service_bus/` → `api_app/queue/` layer: replace `azure-servicebus` SDK calls with `asyncpg` (or `aioodbc` for SQL) + polling loop
- Resource Processor `runner.py`: replace SB session receiver with DB polling loop
- Airlock: either move to Standard SB (small change) or Storage Queue triggers (medium change)
- Remove `servicebus.tf` Premium namespace; add `postgres.tf`

---

## 2. Replace Azure Firewall with NSGs + NVA for Dev/Non-Production Environments

**Potential saving: ~$500–900/month depending on SKU**

Azure Firewall Standard costs ~$912/month fixed (plus $0.016/GB processed). This is the **single biggest cost driver**.

### What the firewall does

- Forces all egress traffic from all subnets through a controlled egress point
- Applies FQDN-based allow-list rules (e.g., `*.azurecr.io`, `pypi.org`, specific Azure endpoints)
- Provides DNS proxy and FQDN resolution for network rules
- Logs all traffic for audit

### Options to reduce firewall costs

**Option A: Azure Firewall Basic SKU (already supported in the codebase)**

The code already supports this via `var.firewall_sku`:
```hcl
# core/terraform/firewall/variables.tf
variable "firewall_sku" {
  type    = string
  default = ""
}
```

Azure Firewall Basic costs ~$300/month (vs $912 for Standard). The trade-off: no FQDN filtering in network rules (application rules only), no threat intelligence. **This is the lowest-effort saving and is already implemented in the code — just set `firewall_sku = "Basic"`.**

Saving: ~$600/month = ~$7,200/year.

**Option B: NVA (Network Virtual Appliance) instead of Azure Firewall**

Use an open-source NVA like pfSense, OPNsense, or Squid proxy on a small VM:
- Provides egress filtering (FQDN allow-list) via Squid
- A Standard_B2s VM (~$35/month) with Squid + iptables would handle this traffic volume easily
- Saving: ~$877/month = ~$10,500/year
- Trade-off: no Azure-native integration, manual updates, operational overhead

This is viable for non-production or single-organisation deployments where regulatory compliance around the firewall product isn't required.

**Option C: NSGs only (no egress inspection)**

For test/dev environments where data confidentiality isn't critical:
- Remove Azure Firewall entirely
- Use NSGs to restrict inter-subnet and outbound traffic at Layer 4 (IP/port)
- NSGs cannot filter by FQDN but can restrict to known service tags (e.g., `AzureContainerRegistry`, `Storage`, `AzureActiveDirectory`)
- Cost: effectively free (NSGs are included in VNet pricing)
- Saving: ~$912/month = ~$10,900/year

**Recommendation:** For production, use Firewall Basic SKU immediately (already supported). For dev/test, use NSGs only. For environments needing FQDN filtering without Azure Firewall cost, evaluate an NVA.

---

## 3. Replace Cosmos DB with PostgreSQL

**Potential saving: $0–100/month (modest unless using provisioned throughput)**

### Current Cosmos DB usage

Two Cosmos DB accounts:
1. **`cosmos-{TRE_ID}`** (SQL API, serverless) — TRE state store. Containers: Resources, Operations, ResourceTemplates, ResourceHistory, AirlockRequests
2. **`cosmos-mongo-{TRE_ID}`** (MongoDB API, serverless) — Porter installation state (bundle outputs)

In **serverless mode**, Cosmos DB charges per Request Unit consumed. At low volume (~1,000 operations/day), this is likely $5–30/month per account. The financial case is modest.

### Why to migrate anyway

The more compelling reasons are **operational simplicity** and **eliminating a specialised technology**:
- Cosmos DB has a quirky query model (SQL-ish but with partition key requirements)
- Serverless Cosmos has latency spikes (cold start on first request)
- Developers unfamiliar with Cosmos DB struggle with it
- No support for complex joins, aggregations, or multi-document transactions
- Migrations require custom scripts (see `api_app/api/routes/migrations.py`)
- Two separate NoSQL APIs (SQL + MongoDB) for what are essentially simple CRUD operations

### What the TRE state data looks like

Resources, operations, and templates are JSON documents with a flat partition key (`id`). Queries are simple:
- `SELECT * FROM c WHERE c.resourceType = 'workspace'`
- `SELECT * FROM c WHERE c.id = @id`
- `SELECT * FROM c WHERE c.workspaceId = @workspaceId`

This is **exactly** the use case that JSONB columns in PostgreSQL handle perfectly.

### Migration approach

Replace Cosmos DB SQL API with PostgreSQL + JSONB:

```sql
CREATE TABLE resources (
    id UUID PRIMARY KEY,
    resource_type TEXT NOT NULL,
    workspace_id UUID,
    data JSONB NOT NULL,
    etag TEXT,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX ON resources (resource_type);
CREATE INDEX ON resources (workspace_id);
CREATE INDEX ON resources USING GIN (data);
```

The `BaseRepository` in `api_app/db/repositories/base.py` is a clean abstraction layer — replacing the Cosmos `ContainerProxy` with a PostgreSQL connection pool is well-contained.

For the MongoDB account (Porter state), Porter itself uses this and you'd need to:
- Use Porter's file-based or PostgreSQL storage plugin instead of MongoDB
- Or keep a cheap MongoDB-compatible database (Azure Cosmos MongoDB serverless is already cheap)
- Or migrate Porter outputs to the same PostgreSQL instance

**Benefit multiplier:** If you've already added PostgreSQL for the queue (section 1), the same instance can serve as TRE state store, Porter state store, and queue database — eliminating both Cosmos DB accounts and the Service Bus Premium namespace from a single shared database.

---

## 4. Fix Issue #4032 — Workspace Endpoint Proliferation (WAF Problem)

**GitHub issue:** https://github.com/microsoft/AzureTRE/issues/4032

### Root cause

Each workspace service (primarily Guacamole) deploys as its own Azure App Service:
- Hostname: `guacamole-{tre_id}-ws-XXXX-svc-XXXX.azurewebsites.net`
- OAuth2 callback URI: `https://guacamole-{tre_id}-ws-XXXX-svc-XXXX.azurewebsites.net/oauth2/callback`
- Registered in Entra ID at provisioning time

These services are accessed via private endpoints inside the workspace VNet. They are **not** routed through the Application Gateway. The AGW only handles:
- `/api/*` → TRE API
- `/` → Static React UI (in Storage Account)

This means there is no single entry point to put a WAF in front of. Each workspace service is independently addressable on `azurewebsites.net`.

### Why this is hard to fix

The OAuth2 redirect URI is the anchor. It must match the actual URL the user's browser hits. Changing the accessible URL requires changing the registered redirect URI. Since there are multiple workspace services per workspace, you need either:
- One redirect URI per service (current design — proliferation)
- A shared auth proxy with a single redirect URI (requires architectural change)
- Path/subdomain routing where auth happens at the ingress layer

### Solution Options

#### Option A: Azure Front Door Premium (recommended for production WAF)

Replace the Application Gateway with Azure Front Door Premium. AFD supports:
- Multiple backends per origin group
- Path-based routing
- Built-in WAF (OWASP rules)
- Custom domains with wildcard certificates
- Dynamic backend configuration via API

Architecture:
```
Internet → Azure Front Door Premium (WAF enabled)
  ├── /api/* → TRE API origin
  ├── /     → Static web origin
  └── /ws/{workspace_id}/* → Workspace service origins (Guacamole etc.)
```

Each Guacamole service would be registered in AFD as an origin. Its OIDC redirect URI would be `https://mytre.example.com/ws/XXXX/oauth2/callback` — a stable, AFD-fronted URL.

**Challenges:**
- AFD Premium costs ~$335/month base + usage. However, this replaces Application Gateway (~$82/month) and adds WAF capability you couldn't practically deploy before.
- Workspace service provisioning must register each new service as an AFD origin (via Terraform or API call at deploy time)
- Guacamole configuration must be updated to use AFD-hosted paths, not direct `.azurewebsites.net` hostnames
- OIDC redirect URI path changes require updating Entra ID app registrations at provisioning time

**Implementation:** Medium-high effort. Primarily affects `templates/workspace_services/guacamole/terraform/web_app.tf` and the Porter bundle's app settings.

#### Option B: Nginx Reverse Proxy in Core VNet (self-hosted, no new Azure service)

Add a small Linux VM or container running Nginx in the `SharedSubnet`. All workspace services route through this internal proxy. The Application Gateway backend is extended to include this proxy.

```
AGW → Nginx (SharedSubnet)
  ├── /ws-XXXX/ → guacamole-...-wsXXXX.privatelink.azurewebsites.net
  └── /ws-YYYY/ → guacamole-...-wsYYYY.privatelink.azurewebsites.net
```

Dynamic configuration: Nginx config is regenerated by a small daemon that watches the TRE API for workspace service changes (or TRE provisions update the Nginx config via Terraform + `az webapp restart`).

This is path-based routing — Guacamole's `OAUTH2_PROXY_REDIRECT_URI` becomes `https://{agw_hostname}/ws-XXXX/oauth2/callback`. The App Service needs to handle the `/ws-XXXX/` path prefix correctly (Guacamole's oauth2-proxy supports this via `--proxy-prefix`).

**Cost:** ~$35/month for a Standard_B2s VM. Saves the AFD cost while unifying ingress.

**Challenges:**
- Nginx config must be dynamically updated on workspace service deploy/delete
- This is a new operational component to manage
- Path prefix handling requires testing with Guacamole's oauth2-proxy

#### Option C: Subdomain-per-Workspace via Wildcard DNS (least effort, solves WAF)

Use a custom domain with a wildcard certificate:
- All workspace services get a subdomain: `ws-XXXX.mytre.example.com`
- Wildcard DNS `*.mytre.example.com → AGW public IP`
- AGW (or AFD) does host-header-based routing to per-workspace backends
- OIDC redirect: `https://ws-XXXX.mytre.example.com/oauth2/callback`

This is the cleanest from a user experience standpoint (one DNS wildcard, one certificate covers everything). The AGW needs:
- One wildcard `*.mytre.example.com` HTTPS listener
- SNI-based routing or URL path maps keyed on host header

**Azure AGW limitation:** Standard_v2 AGW supports multi-site listeners but requires explicit backend configs per hostname. With dynamic workspaces, you'd need programmatic AGW config updates on each workspace service provisioning — feasible via Terraform in the Porter bundle, but adds complexity.

**Recommendation for immediate impact:** Implement Option C (wildcard subdomain + one listener per workspace service in AGW, provisioned by Porter bundle Terraform). This is incremental, requires no new Azure services, and solves the WAF problem — you can then enable WAF_v2 on the existing AGW knowing all traffic passes through it.

#### Option D: Drop WAF requirement for workspace services (pragmatic short-term)

Workspace services (Guacamole) are:
- Accessed only within the VNet via private endpoint
- Protected by Entra ID OAuth2 authentication
- Further restricted to users with workspace membership in Entra ID groups

The attack surface is already low. A WAF primarily adds protection against OWASP-class web attacks (XSS, SQLi, etc.) on the application layer. Given researchers are authenticated Entra ID users and the workspace service doesn't process arbitrary external input, the risk is lower than a public-facing application.

Short-term: accept this risk and document it. Focus engineering effort on higher-value simplifications. Revisit WAF when the endpoint model is cleaner.

---

## 5. Reduce Per-Workspace Resource Footprint

Each workspace currently creates:

| Resource | Purpose | Can it be shared? |
|---|---|---|
| Resource Group | Isolation boundary | No |
| VNet (spoke) | Network isolation | No |
| Key Vault | Workspace secrets | No |
| App Service Plan | Compute for services | **Yes, per-workspace plan across services** |
| Log Analytics workspace | Observability | **Maybe — shared with core** |
| AMPLS | Private monitoring links | **Yes — one per TRE** |
| 5× Storage Accounts (airlock) | Airlock staging | **Could be containers in shared accounts** |
| Application Insights | App telemetry | **Could use core instance** |

**Actionable changes:**

### 5a. Share Log Analytics / Application Insights
Currently each workspace and workspace service creates its own Application Insights and Log Analytics workspace. These are relatively cheap but they add complexity.

Consider:
- One Log Analytics workspace per TRE (not per workspace)
- Resource-level tagging to distinguish workspace data within the shared LLA
- Saves ~$20–50/workspace/month in ingestion costs at low volume

### 5b. Shared Airlock Storage Accounts
Currently each workspace has 5 dedicated storage accounts for airlock staging. At low request volumes, these are nearly empty but each costs a minimum ~$1–2/month. With 10 workspaces that's 50 storage accounts.

Alternative: use containers within shared accounts, with SAS tokens scoped to specific containers. Blob-level private endpoint restrictions can still be enforced at the container level with appropriate RBAC.

### 5c. Don't Deploy Azure Bastion for Every Environment
Bastion costs ~$140/month. Most TRE operations don't require direct VM access. Consider:
- `deploy_bastion = false` for dev/non-production (variable already exists in `variables.tf`)
- Use Azure Bastion Developer SKU (free, 1 concurrent session) when occasional access is needed
- Use VPN gateway or GitHub private runners for admin operations

---

## 6. Porter Bundle Complexity — Long-Term Simplification

Porter (CNAB) provides versioned, self-contained bundle packaging, which is genuinely useful. But it comes with costs:
- Every bundle is a Docker image stored in ACR (storage costs + ACR fees)
- Requires a dedicated VMSS just to run Porter
- Porter stores state in a separate MongoDB instance
- The Docker-in-Docker architecture (VMSS runs Docker, each deployment runs a Docker container) is operationally complex
- Troubleshooting Porter failures requires SSH access via Bastion to the VMSS

### Alternative approach: Direct Terraform via Azure Container Instances

Instead of running Porter on a persistent VMSS, each provisioning operation could:
1. Spin up an Azure Container Instance with the Terraform image + scripts
2. Execute the workspace Terraform directly
3. Store outputs in the TRE state database
4. Container terminates after completion

Benefits:
- No persistent VMSS cost (~$35/month saved)
- No Porter or MongoDB dependency
- Simpler execution model (pure Terraform, no CNAB spec)
- Better horizontal scaling (ACI scales to zero between deployments)

Costs:
- ACI compute per provisioning operation (~$0.10–0.50 per 10-minute deploy)
- Requires re-implementing workspace templates as standalone Terraform modules (not Porter bundles)
- Loses Porter's versioning and parameterisation model (would need to replicate in code)
- Significant migration effort — all existing bundles would need rewriting

**This is a medium-term architecture direction, not a quick win.** Porter should be kept for now, but any new workspace templates could be written to support a non-Porter execution path to keep options open.

---

## 7. Radical Simplification: Single-Database, Minimal Infrastructure Design

This section describes what AzureTRE would look like if redesigned today for a small/medium TRE operator (~5–20 workspaces, ~1,000 provisioning events/day maximum).

### Target architecture

```
Internet → Application Gateway Standard_v2 (or AFD)
             ↓ /api/* and /ws-*/*
         TRE API (App Service, single container)
             ↓ reads/writes
         PostgreSQL Flexible Server (single instance)
           ├── resources table (replaces Cosmos SQL)
           ├── operations table
           ├── templates table
           ├── queue table (replaces Service Bus Premium)
           └── airlock_requests table

Azure Firewall → Azure Firewall Basic SKU (or NSG-only for dev)

Resource Processor:
  → Container App Job (or ACI) triggered by queue polling
  → Executes Terraform directly (or Porter if keeping bundles)
  → Writes outputs back to PostgreSQL

Airlock Processor:
  → Azure Functions with Storage Queue triggers
  → Storage Queue replaces Service Bus queues for airlock events
  → EventGrid → Storage Queue (built-in, no Service Bus needed)
```

### Estimated cost of simplified architecture

| Component | Simplified Cost | Current Cost |
|---|---|---|
| Service Bus Premium | **Eliminated** ($0) | $668/month |
| Cosmos DB SQL | **Eliminated** ($0) | $5–30/month |
| Cosmos DB MongoDB | **Eliminated** ($0) | $5–20/month |
| PostgreSQL Flex B1ms | +$15/month | $0 |
| Azure Firewall | Basic SKU: ~$300/month | $912/month |
| Total savings | **~$970–1,280/month** | — |
| Annual saving | **~$11,600–15,400/year** | — |

This is achievable without changing the networking model, workspace isolation, or Airlock security properties.

### Technologies eliminated

| Eliminated | Replaced by |
|---|---|
| Azure Service Bus Premium | PostgreSQL queue |
| Azure Service Bus Standard (airlock) | Azure Storage Queues |
| Azure Cosmos DB SQL API | PostgreSQL JSONB |
| Azure Cosmos DB MongoDB API | PostgreSQL JSONB or eliminated |
| Azure Firewall Standard | Azure Firewall Basic |

Technologies kept: Application Gateway, App Service, VMSS (or ACI), Azure Functions (optional), EventGrid (for blob events only), Key Vault, Log Analytics, VNet/NSG/private endpoints.

---

## 8. Deployment & Operational Simplification

### 8a. Reduce the number of distinct Terraform state files

Currently each workspace and workspace service is a separate Porter/Terraform state. This is necessary for independent lifecycle management but makes the overall state surface huge. Consider:
- A single "workspace base" module that creates all sub-resources together (VNet + services together, not as separate Porter bundles)
- Reduces the number of ACR images to maintain

### 8b. Reduce the private endpoint sprawl

Each PaaS resource (Cosmos, SB, Key Vault, Storage, App Service, etc.) has its own private endpoint + private DNS zone. This is correct for security but creates many resources to manage. Consider:
- Shared private DNS zones (one per service type across all workspaces)
- This is already partly implemented (`azurewebsites.net` DNS zone is shared)

### 8c. Eliminate Azure Bastion (or use Developer SKU)

For test environments, use `deploy_bastion = false`. Admin access can use:
- VPN gateway (cheaper for persistent admin access)
- GitHub private hosted runners inside the VNet
- Just-in-time VM access via Azure Defender for Servers

### 8d. Reduce App Service Plans

Currently the core uses one App Service Plan for API, Gitea (shared service), and Nexus. Workspace services each create their own plan. Consider:
- Elastic Premium App Service Plan for the core (scales to zero when idle)
- Workspace services share the workspace's App Service Plan (already the case for Guacamole)

---

## Priority Recommendations

| Priority | Change | Effort | Monthly Saving |
|---|---|---|---|
| 1 (Immediate) | Set `firewall_sku = "Basic"` for non-prod environments | Minutes | ~$600 |
| 2 (Short-term) | Replace Service Bus Premium with PostgreSQL queue | 2–4 weeks | ~$650 |
| 3 (Short-term) | Replace Cosmos DB SQL with same PostgreSQL instance | 2–3 weeks | ~$20 (but big operational gain) |
| 4 (Medium-term) | Fix #4032 via wildcard subdomain + AGW multi-site listeners (Option C) | 4–6 weeks | $0 (enables WAF) |
| 5 (Medium-term) | Migrate Airlock from SB to Storage Queues | 2–3 weeks | $10 (enables Standard SB → free) |
| 6 (Long-term) | Replace VMSS+Porter with ACI+Terraform | 3–6 months | ~$35 + operational complexity |

The single highest-impact, lowest-risk change is switching to **Azure Firewall Basic SKU** for any environment where Azure Firewall Standard's threat intelligence and FQDN network rules are not strictly required. This is already supported in the codebase via `firewall_sku` variable.

The second highest-impact change is replacing **Service Bus Premium with a PostgreSQL queue**. The session semantics are the only reason for Premium, and they're straightforwardly replicable in SQL. This also provides an opportunity to consolidate on PostgreSQL for the state store, eliminating two Cosmos DB accounts and simplifying the data layer significantly.
