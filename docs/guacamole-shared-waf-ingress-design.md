# Shared WAF-Protected Ingress for Guacamole — Design Discussion

## Context & goal

Today AzureTRE deploys a **dedicated Guacamole workspace service in each secure workspace**. Each
instance:

- runs as a Linux Web App **inside the workspace's own vnet** (`vnet-<tre>-ws-<id>`, `WebAppsSubnet`),
- has a user-assigned managed identity scoped to **that workspace's Key Vault only** (`Key Vault
  Secrets User`),
- reaches VMs on **that workspace's protected subnet** directly (RDP),
- validates a token whose `AUDIENCE` is the **per-workspace app registration** client id.

The original idea was to collapse this into a **single shared Guacamole service** for the whole TRE,
so users have one endpoint regardless of which workspace their VM is in.

The **real driver** turned out to be cost: we want a **WAF** in front of Guacamole, and standing up
an Application Gateway + WAF in front of ~100 per-workspace endpoints is prohibitively expensive. The
goal is therefore **one WAF-protected ingress**, not necessarily one Guacamole.

---

## Key finding: share the ingress, not the broker

The goal (a WAF-protected ingress) and the dangerous part (a shared Guacamole broker) are
**separable**. They are different tiers.

### Why a shared Guacamole *broker* is dangerous

Today, four isolation boundaries all line up on the workspace boundary and reinforce each other:

| Boundary | How it's enforced today | Scope |
|---|---|---|
| **Network reachability** | Guacamole web app runs *inside the workspace vnet* | Can only route to that workspace's VMs |
| **Credential access** | Managed identity = `Key Vault Secrets User` on the *workspace* Key Vault only | Can only read that workspace's VM admin creds |
| **Token / identity** | `AUDIENCE` = per-workspace app-registration client id | Token itself proves workspace membership |
| **API authorization** | `WORKSPACE_ID` / `SERVICE_ID` pinned; API scopes user-resources | Can only list VMs in that workspace |

A **shared broker** would need network line-of-sight into *every* workspace subnet **and** read access
to *every* workspace's VM credentials. An RCE/SSRF in that one node becomes a pivot into every
workspace's VMs and admin credentials across the whole TRE — moving from "compromise = one workspace"
to "compromise = the whole estate." That runs against the core premise of a TRE / data safe haven and
would likely fail an accreditation review even with perfect code.

### Why a shared *WAF/ingress* is safe

A WAF / Application Gateway is an **L7 HTTP reverse proxy**. To do its job it only needs to reach the
Guacamole **web front-end** (oauth2-proxy → Guacamole client/WebSocket tunnel). It does **not** need
routes into any VM subnet, does **not** need Key Vault/VM credentials, and does **not** participate in
the RDP session.

| Shared component | Routes to VM subnets? | KV/VM creds? | Terminates RDP? | Compromise impact |
|---|---|---|---|---|
| Shared Guacamole **broker** | Yes, all | Yes, all workspaces | Yes | Full VM access, TRE-wide |
| Shared App Gateway + **WAF** | No — only L7 to the Guac frontend | No | No | Can tamper HTTP to frontends, but must still pass each workspace's oauth2-proxy **and** the plugin's per-workspace token validation |

Each workspace keeps its **own** Guacamole, oauth2-proxy, app registration, managed identity, and
network placement. The shared component just chooses which backend to forward to. All four isolation
boundaries stay intact.

The WAF also earns its place: it sits **in front of** oauth2-proxy, so it inspects *unauthenticated*
traffic (login/callback and any pre-auth surface in tomcat/Guacamole/oauth2-proxy) — defense-in-depth
against future CVEs in that stack, from one control point.

---

## Routing method: host-based, not path-based

Use **host-based** routing (`ws1.guac.tre.example`, `ws2.guac.tre.example`, …), **not** path-based
(`guac.tre.example/ws1/…`).

Path-based routing across a security boundary is dangerous:

- **Parser mismatch / path confusion.** The routing tier and the backend (tomcat/oauth2-proxy) can
  disagree about where the `/ws1` prefix ends (`%2e%2e`, double-encoding, `//`, `;`-params,
  backslashes, `/ws1/..%2fws2/`). If they disagree, auth/routing can be applied to one workspace while
  content is served from another. This bites hardest precisely when the path prefix *is* the tenant
  boundary.
- **Shared origin = shared cookies.** One hostname = one browser origin; oauth2-proxy session cookies
  aren't strongly path-isolated, so a ws1 session rides along to ws2 requests — undoing the
  per-workspace oauth2-proxy separation.
- **Messy OIDC redirect URIs** (`/ws1/oauth2/callback` rewriting).

**Host-based routing aligns the routing key with the isolation boundary**: distinct origin per
workspace → browser enforces cookie/origin isolation for free, clean redirect URIs, and the routing
decision is on the Host header (simpler and less manipulable than path parsing). It also fits the
existing per-workspace OIDC redirect URIs with zero auth changes.

**Rule: route by host, and never let path be what separates tenants.**

---

## Beating the ~100-backend limit — don't chain gateways

A single Application Gateway v2 tops out around **~100 listeners / backend pools / rules**. Do **not**
put a gateway in front of gateways (extra hop + complexity for nothing). Two clean options:

### Option A — DNS-shard across a few App Gateways
Because routing is host-based, `ws1…ws80` resolve to Gateway A, `ws81…ws160` to Gateway B, etc. Each
request hits exactly one gateway — no chaining, no extra hop. You pay for a *small* number of WAFs
(2–3), not 100.

### Option B — One App Gateway → nginx fan-out (the cost-optimal one)
Put a **single wildcard listener** on the App Gateway (`*.guac.tre.example`) → one backend pool = the
nginx tier. WAF inspects there. nginx then fans out **by Host** to all N per-workspace Guacamole
backends. nginx has no practical upstream limit, so **the App Gateway 100 ceiling is never hit** (one
listener, one backend pool regardless of workspace count).

### Option C — Azure Front Door WAF → Private Link origins
One global WAF that host-routes to per-workspace origins. "One WAF, one hop, no limit" — but Front Door
is a **global edge** service (traffic → nearest POP → origin region). Great for internet-facing TRE;
for a private/internal-only TRE it may add latency and egress semantics you don't want.

---

## nginx fan-out: the two things that must be right

The nginx tier is fine for throughput (long-lived WebSocket reverse proxying is exactly what nginx is
built for), provided:

1. **Run a horizontally-scaled tier, not one box.** 2+ nginx replicas (VMSS or container replicas) in
   the App Gateway backend pool. Stateless host-based proxying → no session affinity, scales out
   trivially, removes the single-point-of-failure. Automate config from TRE state (template `server`
   blocks; graceful `nginx -s reload` on workspace create/delete — reloads don't drop connections).
2. **Avoid the open-proxy footgun.** Do **not** derive the backend from the Host header dynamically
   (`proxy_pass https://$host`) — that turns nginx into an open relay / SSRF pivot. Use an **explicit
   allowlist**: one `server` block per workspace host (or `map $host $upstream` with a **deny/444
   default**), so only known workspace hostnames resolve to their known Guacamole private endpoint.

---

## Hops & latency

You already traverse several proxies before any shared ingress:

```
Browser → oauth2-proxy → guacamole-webapp → guacd → RDP → VM
          └────────── same container (localhost) ──────────┘   └ vnet hop
```

The first three are localhost (effectively free); the only real baseline network hop is guacd→VM.
Shared ingress adds hops *in front*:

| Design | Added ingress hops | WAF count | Backend limit |
|---|---|---|---|
| **A** — DNS-sharded App Gateways | **1** (App GW) | a few (2–3) | 100 / gateway |
| **B** — One App GW → nginx fan-out | **2** (App GW + nginx) | 1 | none |
| **C** — Front Door → Private Link origins | **1** (but at the edge) | 1 | high |

**Why the hops are cheap:** once the WebSocket tunnel is established, each proxy hop is **forwarding
frames bidirectionally**, not doing a request/response cycle per RDP frame. The expensive part (TLS
termination) happens at **connection setup**, so extra hops add to *session-open* time (one-time), not
interactive keystroke-to-screen latency.

**In-region / peered-vnet numbers:**
- Inter-resource RTT ≈ 0.5–2 ms per hop.
- Option A adds ~1–2 ms; Option B adds ~2–4 ms to the interactive loop.
- Against the user's internet RTT to Azure (10–50 ms) and guacd→VM RDP, this is imperceptible (RDP
  feels fine past 100 ms RTT).

**The thing that actually hurts is hop *distance*, not count.** A same-region hop is sub-ms-to-few-ms;
a hop that crosses regions or bounces to a public edge is 10–70 ms and stacks badly.

> **Rule: keep every ingress hop (App Gateway, nginx) in the same region — ideally the same or a peered
> vnet — as the workspace Guacamole endpoints.** Then even Option B's two hops cost single-digit ms.

This is also the caveat on Option C: Front Door's "1 hop" is a *global edge* hop, not an in-region one.

---

## Recommendation

Given the driver is cost (one WAF, not ~100):

> **App Gateway with a single wildcard WAF listener → horizontally-scaled nginx tier (host-based
> fan-out, allowlisted upstreams) → per-workspace Guacamole (unchanged).**

- One WAF to pay for and patch.
- No App Gateway backend-limit problem — the gateway sees one backend (nginx).
- Workspace isolation fully preserved: nginx only does L7 host routing, holds no KV/VM creds, has no
  VM-subnet routes; each workspace keeps its own oauth2-proxy, app registration, identity, and network
  placement; the plugin still cryptographically re-validates the token per workspace.
- Scales by adding nginx replicas, not gateways.

The latency delta between Options A and B is a couple of ms in-region — below perceptible threshold for
RDP — so decide A vs. B on **cost vs. operational surface**, not latency. Option A (sharded App
Gateways) has the fewest hops; Option B has one WAF and the lowest cost.

**Two non-negotiables regardless of option:**
1. **Host-based routing** (never path-based across the tenant boundary).
2. **Allowlisted nginx upstreams with a deny default** (never dynamic Host→backend).
