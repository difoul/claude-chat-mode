---
marp: true
theme: default
paginate: true
size: 16:9
header: 'Terraform Module Lifecycle & Design'
html: true
---

<style>
section { font-size: 23px; }
h1 { color: #1e293b; margin-bottom: 10px; }
h2 { color: #334155; margin-top: 0; }
/* Layout */
.cols { display: flex; gap: 20px; align-items: stretch; }
.cols.top { align-items: flex-start; }
/* Cards */
.card { flex: 1; border-radius: 14px; padding: 16px 20px; color: #fff; }
.card small { opacity: .85; font-size: 19px; }
.card ul { margin: .4em 0; padding-left: 1.2em; font-size: 20px; }
/* Tier colors */
.bronze   { background: #b45309; }
.silver   { background: #64748b; }
.gold     { background: #ca8a04; }
.platinum { background: #7c3aed; }
.blue     { background: #2563eb; }
.green    { background: #059669; }
.slate    { background: #334155; }
/* Section divider slides */
section.dark { background-color: #1e293b; color: #e2e8f0; }
section.dark h1 { color: #ffffff; font-size: 48px; }
section.dark h2 { color: #94a3b8; font-weight: 400; }
section.dark p  { color: #cbd5e1; }
section.subsec { background-color: #1e3a5f; color: #e2e8f0; }
section.subsec h2 { color: #93c5fd; font-weight: 400; font-size: 36px; }
/* Tier stack */
.t-row { color: #fff; border-radius: 10px; padding: 11px 20px;
         display: flex; align-items: center; gap: 20px; margin-bottom: 5px; }
.t-row b { width: 90px; font-size: 20px; flex-shrink: 0; }
.t-row span { font-size: 19px; opacity: .92; }
/* In/Out boxes */
.box { flex: 1; border: 3px solid; border-radius: 14px; padding: 14px 18px; }
.box h3 { margin: 0 0 .5em; font-size: 20px; }
.box ul { margin: .3em 0; padding-left: 1.1em; font-size: 19px; line-height: 1.6; }
.in  { border-color: #059669; background: #ecfdf5; }
.out { border-color: #d97706; background: #fffbeb; }
/* Flow diagrams */
.flow { display: flex; align-items: center; gap: 10px; justify-content: center; margin-top: 16px; }
.step { background: #1e293b; color: #fff; border-radius: 12px; padding: 14px 12px;
        flex: 1; text-align: center; font-size: 20px; line-height: 1.5; }
.step small { font-size: 17px; opacity: .8; display: block; margin-top: 4px; }
.arrow { font-size: 32px; color: #94a3b8; flex-shrink: 0; }
/* Rule callout */
.rule { background: #1e293b; color: #fff; border-radius: 12px;
        padding: 13px 20px; margin: 10px 0; font-size: 21px; line-height: 1.5; }
/* Tag chips */
.chip { display: inline-block; background: #e2e8f0; color: #0f172a; border-radius: 999px;
        padding: 6px 12px; margin: 4px; font-family: monospace; font-size: 17px; }
/* Code blocks */
pre { font-size: 17px !important; }
/* Tight list */
ul.tight li { margin: .15em 0; }
/* Rationale box */
.why { background: #f1f5f9; border-left: 4px solid #2563eb; border-radius: 0 8px 8px 0;
       padding: 10px 16px; margin-top: 12px; font-size: 20px; line-height: 1.55; }
</style>

<!-- _paginate: false -->
<!-- _header: '' -->

# Terraform Modules
## How We Build Them, and How They Grow

<div class="cols" style="margin-top:28px;">
  <div class="card blue">
    <b>Part 1 — The Four Tiers</b><br>
    <small>What they are, what each delivers, and why this structure exists.</small>
  </div>
  <div class="card green">
    <b>Part 2 — The Development Guide</b><br>
    <small>Best practices, key design decisions, and the standard interfaces.</small>
  </div>
</div>

<br>

*Platform team · 2026-06-10*

---
<!-- _class: dark -->
<!-- _paginate: false -->
<!-- _header: '' -->

# Part 1
## The Four Tiers

---

# The Four Tiers — Overview

Each tier adds capability on top of the last. A module is **upgraded in place** — never rewritten from scratch.

<div style="margin-top:14px;">
  <div class="t-row" style="background:#7c3aed;">
    <b>Platinum</b>
    <span>↳ everything below + multi-region deployment · cross-region dashboards · failover configuration</span>
  </div>
  <div class="t-row" style="background:#ca8a04;">
    <b>Gold</b>
    <span>↳ everything below + backup &amp; recovery · backup health alerts · recovery validation</span>
  </div>
  <div class="t-row" style="background:#64748b;">
    <b>Silver</b>
    <span>↳ everything below + high availability · diagnostic settings · baseline alerts</span>
  </div>
  <div class="t-row" style="background:#b45309;">
    <b>Bronze</b>
    <span>Private networking · CMK encryption · security baseline from the service assessment</span>
  </div>
</div>

<br>

> 🔒 Before any tier work begins: the service must pass a **security review** → usage guidelines + a custom Azure role per environment.

---

# Bronze — Security Baseline

<div class="cols top">
  <div style="flex:1.1;">

**What it adds**
- Terraform module implementing all security controls from the assessment
- Private networking (private endpoints, no public access)
- Encryption — Microsoft-managed keys by default, CMK opt-in via the `encryption` interface
- Forbidden configurations blocked at the module level
- User guide — first version
- Usage examples

<br>

**Objective:** Get a working, secure module into teams' hands as fast as possible. Availability and backup come later.

  </div>
  <div style="flex:0.9; background:#fef9f0; border-radius:14px; padding:16px 20px;">

**Rationale**
> The security review is the gate, not feature completeness. Bronze ships when the service is safe to use — nothing more.

<br>

**Right tier for**
- Dev / test environments
- Proof of concept and prototypes
- Internal tools, low business impact
- Non-production workloads

<br>

**Ready for Silver when** the module is published, used by at least one team, no open security findings.

  </div>
</div>

---

# Silver — High Availability + Basic Monitoring

<div class="cols top">
  <div style="flex:1.1;">

**What it adds**
- Zone-redundant HA (configurable, disabled by default for non-prod)
- Diagnostic settings → Log Analytics workspace
- Baseline alerts: availability / health + a key performance metric
- Configurable thresholds, shared action group variable
- Updated user guide
- Bronze → Silver upgrade guide (mandatory)

<br>

**Objective:** A single failure — one zone, one instance — must not take the service down. And teams need to know when something is wrong.

  </div>
  <div style="flex:0.9; background:#f0f9ff; border-radius:14px; padding:16px 20px;">

**Rationale**
> Availability and data protection are separate concerns.
> Silver adds resilience; backup (Gold) adds protection.
> Keeping them separate lets teams move at their own pace.

<br>

**Right tier for**
- Production workloads where availability matters but data loss is acceptable
- Medium-criticality services needing basic observability

<br>

**Ready for Gold when** HA is tested (zone failure simulated), alerts are active and verified.

  </div>
</div>

---

# Gold — Backup & Recovery + Extended Monitoring

<div class="cols top">
  <div style="flex:1.1;">

**What it adds**
- Backup with configurable retention (minimum enforced by the Data Retention Policy)
- Soft delete enabled, backup data isolated from the protected resource
- Point-in-time restore where the service supports it
- Backup health alerts: job failure · RPO breach · recovery point age
- Backup metrics in Log Analytics
- Silver → Gold upgrade guide (mandatory)

<br>

**Objective:** Protect data. Teams can recover from loss, accidental deletion, or corruption within a defined window.

  </div>
  <div style="flex:0.9; background:#f0fdf4; border-radius:14px; padding:16px 20px;">

**Rationale**
> Backup adds real operational complexity — retention policies, restore testing, health monitoring.
> It is a separate commitment, not a default.

<br>

**Right tier for**
- Business-critical apps storing recoverable data
- Workloads with retention or compliance requirements
- Services where data loss has significant business or regulatory impact

<br>

**Ready for Platinum when** a restore test has passed, all backup alerts are active and verified.

  </div>
</div>

---

# Platinum — Multi-Region + Full Monitoring

<div class="cols top">
  <div style="flex:1.1;">

**What it adds**
- Primary + secondary region, configurable failover (auto or manual)
- Secondary region fully provisioned by the module — no manual steps
- Traffic routing layer where required (Front Door / Traffic Manager)
- Cross-region Azure Monitor workbook covering both regions
- All Silver + Gold alerts replicated to the secondary region
- Regional availability alert — fires when primary becomes unavailable
- Gold → Platinum upgrade guide (mandatory)

<br>

**Objective:** Survive a full regional outage. Traffic fails over within defined RPO/RTO targets.

  </div>
  <div style="flex:0.9; background:#faf5ff; border-radius:14px; padding:16px 20px;">

**Rationale**
> Multi-region is a step change in cost and complexity.
> Building it in from day one would over-engineer every module.
> It is the top of the stack — reserved for truly mission-critical services.

<br>

**Right tier for**
- Services that cannot tolerate a regional outage
- Strict RPO/RTO requirements
- Global applications, high-availability compliance obligations

<br>

**Platinum is the final tier.**

  </div>
</div>

---

# What Each Tier Delivers

| Deliverable | Bronze | Silver | Gold | Platinum |
|---|:---:|:---:|:---:|:---:|
| Terraform module | ✓ | ✓ | ✓ | ✓ |
| User guide | Created | Updated | Updated | Updated |
| Usage examples | ✓ | ✓ | ✓ | ✓ |
| Upgrade guide | — | ✓ | ✓ | ✓ |
| Diagnostic settings | — | ✓ | ✓ | ✓ |
| Baseline alerts | — | ✓ | ✓ | ✓ |
| Backup | — | — | ✓ | ✓ |
| Backup health alerts | — | — | ✓ | ✓ |
| Multi-region | — | — | — | ✓ |
| Cross-region dashboards | — | — | — | ✓ |

<br>

<small>The upgrade guide is mandatory from Silver onward. It must cover: new variables, step-by-step apply instructions, state changes, downtime impact, and how to validate the new features.</small>

---
<!-- _class: dark -->
<!-- _paginate: false -->
<!-- _header: '' -->

# Part 2
## The Development Guide

---
<!-- _class: subsec -->
<!-- _paginate: false -->
<!-- _header: '' -->

## 2.1 — Best Practices & Recommendations

---

# Before You Start

<div class="rule">🔒 A module cannot be built until the security team has finished the service assessment.</div>

The assessment produces two outputs — both must be available before any Terraform work begins:

<div class="cols" style="margin-top:18px;">
  <div class="card slate">
    <b>Usage guidelines</b><br>
    <small>Which configurations are safe, which are forbidden, which interfaces apply and how they map to this service.</small>
  </div>
  <div class="card slate">
    <b>Custom Azure role — one per environment</b><br>
    <small><code>[DEV] …</code> · <code>[SIM] …</code> · <code>[UAT] …</code> · <code>[PRD] …</code><br>The module builds the role name from <code>var.environment</code> at runtime. The role must exist before the first deploy.</small>
  </div>
</div>

<br>

> See: *Service Assessment Request Process (TICKET-01)*

---

# Module Structure

Every module uses this exact layout:

```
terraform-azure-<service>/
├── main.tf              Core resource definitions
├── variables.tf         All input variable declarations
├── outputs.tf           All output declarations
├── versions.tf          Terraform and provider version constraints
├── VERSION              Module version — written by the release pipeline
├── CHANGELOG.md         Keep a Changelog — authors add to [Unreleased]
├── .terraform.lock.hcl  Provider version and checksum pins
└── README.md            User guide — kept up to date at each tier
```

Sub-modules go under `modules/`. Sub-resources that require elevated permissions to manage live in their own separate module — not inside the service module (see *Split at permission boundaries*).

Repository name: `terraform-azure-<service>` (lowercase, hyphens only).

---

# Base Variables & Variable Rules

Every module exposes this **base set** — always, without exception:

<div style="margin-bottom:14px;">
  <span class="chip">application_code</span><span class="chip">environment</span><span class="chip">location</span><span class="chip">object_index</span><span class="chip">target_resource_group_name</span><span class="chip">company</span><span class="chip">owner</span><span class="chip">tags</span><span class="chip">source_repo</span>
</div>

The module composes the resource name from these — <code>&lt;type&gt;-&lt;application_code&gt;-&lt;environment&gt;-&lt;object_index&gt;</code> — so the naming convention is enforced by the module, not trusted to the caller.

On top: interface variables (Part 2.3) then service-specific variables from the assessment.

**Rules for all variables:**

<div class="cols top" style="margin-top:8px;">
  <div style="flex:1;">
  <ul class="tight">
    <li>Every variable has <code>description</code> and <code>type</code></li>
    <li>Use <code>validation</code> blocks — catch bad input at plan time, not at apply</li>
    <li>Declare secrets and credentials as <code>sensitive = true</code></li>
  </ul>
  </div>
  <div style="flex:1;">
  <ul class="tight">
    <li>Never hardcode environment-specific values (regions, names, IDs)</li>
    <li>Never create a resource group inside the module — the RG is always passed in</li>
  </ul>
  </div>
</div>

`environment` drives the custom-role lookup and must match the role naming exactly: `dev`, `sim`, `uat`, `prd`.

---

# Code Quality

<div class="cols top">
  <div style="flex:1;">

**Use `for_each`, not `count`**
`count` makes resources address-indexed — removing one item renumbers all the others. `for_each` with a map keeps addresses stable.

**No `depends_on` unless unavoidable**
Express dependencies through resource references. Explicit `depends_on` forces full re-creates and hides the real dependency.

**Outputs**
- Every output has a `description`
- Always expose the resource ID
- Expose what downstream modules need: endpoint, identity, `private_endpoint_dns`
- Declare sensitive outputs as `sensitive = true`

  </div>
  <div style="flex:1;">

**Forbidden configurations — hardcoded or blocked by validation in every module:**

| Blocked | Reason |
|---|---|
| Public network access enabled | All services use private networking |
| Soft delete disabled (where supported) | Prevents accidental data loss |
| TLS below minimum version | Enforced encryption standard |
| Creating a resource group | Modules deploy into an existing RG |
| Private DNS zone group on PE | DNS is wired externally |

<small>Two documented exceptions: ingress services (App Gateway, Front Door) are exempt from the public-access rule; AKS private cluster must register its own Private DNS zone.</small>

  </div>
</div>

---

# Versioning & CI Pipeline

<div class="cols top">
  <div style="flex:1;">

**Versioning — semantic versioning**

`MAJOR.MINOR.PATCH`

- **MAJOR** — breaking change: interface rename, variable removal, changed defaults that break existing configs
- **MINOR** — new backwards-compatible feature
- **PATCH** — bug fix, doc update
- The release pipeline writes the version into `VERSION` before tagging — the module reads its own version at runtime
- Every change adds an entry under `[Unreleased]` in `CHANGELOG.md` ([Keep a Changelog](https://keepachangelog.com/en/1.1.0/)) — the pipeline turns it into the release notes
- Pin provider versions with `~>` (patch updates only)
- Commit `.terraform.lock.hcl` for reproducible builds

  </div>
  <div style="flex:1;">

**CI pipeline — all steps must pass before publish**

| Step | Tool | What it checks |
|---|---|---|
| Format | `terraform fmt -check` | Consistent formatting |
| Validation | `terraform validate` | Valid configuration |
| Linting | `tflint` | Best-practice rules |
| Security scan | `checkov` | No critical / high findings |
| Docs | `terraform-docs` | README matches variables + outputs |

A failed step blocks publish. No exceptions.

  </div>
</div>

---
<!-- _class: subsec -->
<!-- _paginate: false -->
<!-- _header: '' -->

## 2.2 — Key Design Decisions

---

# The Module Boundary — What Goes Where

**One module deploys one service into infrastructure it does not own.**

<div class="cols" style="margin-top:10px;">
  <div class="box in" style="flex:1.05;">
    <h3 style="color:#059669">✅ What the module creates</h3>
    <ul>
      <li>The service resource</li>
      <li>Its own managed identity (when needed)</li>
      <li>Role grants for the module's own identities</li>
      <li>Private endpoints (no DNS zone group)</li>
      <li>Governance and tracking tags on every resource</li>
      <li>Diagnostic settings and alerts (from Silver)</li>
      <li>Backup configuration (from Gold)</li>
    </ul>
  </div>
  <div style="flex:0.95; display:flex; flex-direction:column; gap:10px;">
    <div style="border:2px solid #64748b; background:#f8fafc; border-radius:12px; padding:11px 16px;">
      <b style="color:#334155;">📥 Passed in by the caller</b>
      <ul style="font-size:19px; margin:.4em 0; padding-left:1.1em; line-height:1.6;">
        <li>Resource group and subnets — module deploys into these, never creates them</li>
        <li>IDs of sub-resources managed by separate modules (e.g. an encryption key ID)</li>
      </ul>
    </div>
    <div style="border:2px solid #d97706; background:#fffbeb; border-radius:12px; padding:11px 16px;">
      <b style="color:#d97706;">🏛️ Central layer (after deploy)</b>
      <ul style="font-size:19px; margin:.4em 0; padding-left:1.1em; line-height:1.6;">
        <li>App team and user access grants</li>
        <li>Cross-service role assignments</li>
        <li>Pipeline role grants needed to operate data-plane resources</li>
        <li>DNS registration for private endpoints</li>
      </ul>
    </div>
  </div>
</div>

<div class="why"><b>Rationale:</b> a module that owns shared infrastructure — RG, VNet, DNS zones — can accidentally destroy it on upgrade or deletion. A module that manages its consumers' access becomes a bottleneck for every permission change. Keeping the boundary tight means each module can be deployed, upgraded, and replaced without side effects.</div>

---

# The Self-Grant Rule — When Can a Module Assign a Role?

<div class="rule">A module may assign a role only when: (1) the target identity was <b>created by this module</b>, and (2) one of the module's own resources <b>needs that grant at create time</b>.</div>

<div class="cols" style="margin-top:14px;">
  <div style="flex:1; background:#ecfdf5; border-radius:12px; padding:14px 18px; border:2px solid #059669;">
    <b style="color:#059669">✅ Self-grant — inside the module</b>
    <ul style="font-size:19px; margin-top:8px;">
      <li>Module's own MI → whitelisted custom role on a resource <i>this module created</i>, scoped as tightly as possible</li>
    </ul>
    <div style="font-size:18px; color:#374151; margin-top:8px; padding-top:8px; border-top:1px solid #bbf7d0;">
      Examples: MI → role on its encryption key &nbsp;·&nbsp; Backup Vault MI → role on the protected resource
    </div>
  </div>
  <div style="flex:1; background:#fffbeb; border-radius:12px; padding:14px 18px; border:2px solid #d97706;">
    <b style="color:#d97706">🏛️ Central layer — not in the module</b>
    <ul style="font-size:19px; margin-top:8px;">
      <li>Deploying service principal → role needed to manage data-plane resources (e.g. Key Vault Operator)</li>
      <li>Any identity not created by this module → access to resources this module created (e.g. an app connecting to a database, a service reading from a queue)</li>
    </ul>
  </div>
</div>

<div class="why"><b>Rationale:</b> if a module could assign arbitrary roles, a misconfigured or compromised pipeline could escalate privileges. The self-grant rule — enforced by the deploying SP's ABAC condition (whitelisted custom roles, managed-identity targets only) — limits the blast radius to exactly what the module needs to function.</div>

---

# Private Networking — The DNS Rule

**The module creates private endpoints. It never registers them in a Private DNS zone.**

<div class="flow" style="margin-top:18px;">
  <div class="step">🔌 <b>Private Endpoint</b><small>Created by the module<br>No <code>private_dns_zone_group</code></small></div>
  <div class="arrow">→</div>
  <div class="step">📤 <b>Output</b><small><code>private_endpoint_dns</code><br>FQDN + private IP pairs<br>across all endpoints</small></div>
  <div class="arrow">→</div>
  <div class="step">🌐 <b>DNS Registration</b><small>Done by the caller<br>or a central DNS module<br>outside this module</small></div>
</div>

<div class="why"><b>Rationale:</b> Granting a module write access to a DNS zone means granting it write access to every record in that zone — including records that belong to other services. The module outputs FQDN and IP pairs instead, and the DNS owner handles registration.</div>

> **Only exception:** AKS private cluster must register a Private DNS zone for its API server. This is the single documented exception to this rule.

---

# Split at Permission Boundaries

**When a resource requires permissions the service module should not hold, it lives in its own module. Modules communicate via resource IDs.**

<div class="flow" style="margin-top:18px;">
  <div class="step">🔐 <b>Module A</b><small>Holds the elevated permission<br>Creates the sub-resource<br>Outputs its <b>ID</b></small></div>
  <div class="arrow">→</div>
  <div class="step" style="background:#b45309;">🛠️ <b>Module B</b><small>Receives the ID as input<br>No extra permission needed<br>Uses it directly</small></div>
  <div class="arrow">→</div>
  <div class="step">📦 <b>Consumer</b><small>Wires output of A<br>into input of B<br>in the app repo</small></div>
</div>

**Example:** A service module supports customer-managed encryption but should not carry the vault data-plane role. That role and the key creation live in a separate keys module, which outputs the key ID. The service module receives the ID as an input — no elevated permission needed.

<div class="why"><b>Rationale:</b> bundling a resource into a module inflates its permission footprint for every deploy — even when the feature is not used. Splitting at the boundary keeps each module's permissions minimal and auditable, and means each module can be upgraded or replaced without touching the other.</div>

---

# One Apply — A Module Deploys Its Full Resource Lifecycle

**A module provisions everything its resource needs to function at create time — in a single apply. Nothing is manually prepared beforehand.**

<div class="flow" style="margin-top:16px;">
  <div class="step">① <b>Dependencies</b> <i style="font-size:16px; opacity:.7;">(if needed)</i><small>Whatever the resource needs<br>at create time — MI,<br>config resource, …</small></div>
  <div class="arrow">→</div>
  <div class="step">② <b>Bootstrap grant</b> <i style="font-size:16px; opacity:.7;">(if needed)</i><small>Only if step ① creates an identity<br>that needs a role before the<br>resource can be created</small></div>
  <div class="arrow">→</div>
  <div class="step">③ <b>Service resource</b><small>References outputs from ①②<br>Terraform resolves the order<br>from resource references</small></div>
</div>

**Example:** a PostgreSQL server with customer-managed encryption needs an MI (step ①) and a self-grant scoped to the key (step ②) before the server can be created (step ③). All three deploy in one apply.

<div class="why"><b>Rationale:</b> if a module requires manual preparation (creating an identity, granting a role by hand) or two sequential applies, it creates hidden ordering dependencies that break automation and make upgrades error-prone. A module that needs "just one manual step first" will inevitably be run in the wrong order.</div>

---

# Deployment Tracking — Every Resource Is Tagged

**Every resource the module creates carries the full tracking tag set. Caller tags cannot override governance or tracking.**

Merge order — later entries win:

<div class="flow" style="margin-top:10px; margin-bottom:14px;">
  <div class="step" style="background:#334155;">📥 <b>var.tags</b><small>Business tags<br>from the caller</small></div>
  <div class="arrow">→</div>
  <div class="step" style="background:#0f766e;">🏛️ <b>governance_tags</b><small><code>company</code> · <code>owner</code><br>Override caller tags</small></div>
  <div class="arrow">→</div>
  <div class="step" style="background:#1e40af;">🔒 <b>tracking_tags</b><small>Always win<br>Cannot be overridden</small></div>
</div>

Tracking tags stamped on every resource:

<div style="margin-top:4px;">
  <span class="chip">managed_by = terraform</span>
  <span class="chip">source_repo = …</span>
  <span class="chip">module_name = …</span>
  <span class="chip">module_version = …</span>
  <span class="chip">deployed_by = &lt;SP object_id&gt;</span>
</div>

`module_version` is read from the `VERSION` file at apply time — always accurate. No `timestamp()` tag — it changes on every apply and causes endless drift.

<div class="why"><b>Rationale:</b> we must always be able to answer "who deployed this, with which module version, from which repo" — for compliance audits, cost attribution, and incident response. The merge order ensures tracking data cannot be accidentally or intentionally overwritten by a caller.</div>

---
<!-- _class: subsec -->
<!-- _paginate: false -->
<!-- _header: '' -->

## 2.3 — The Standard Interfaces

---

# The Five Standard Interfaces

A module implements the interfaces **that apply to its service** — using these exact names — and omits the rest.

<div class="cols" style="margin-top:18px;">
  <div class="card bronze"><b>networking</b><br><small>Private endpoints — Bronze</small></div>
  <div class="card bronze"><b>encryption</b><br><small>CMK via key ID — Bronze</small></div>
  <div class="card silver"><b>high_availability</b><br><small>Zone redundancy — Silver</small></div>
  <div class="card gold"><b>backup</b><br><small>Retention + recovery — Gold</small></div>
  <div class="card platinum"><b>multi_region</b><br><small>Geo-replication — Platinum</small></div>
</div>

<br>

**The key principle:** each interface describes *intent*. The module translates that intent into the correct setting for its service.
The caller asks for "high availability" — the module knows what that means for this specific service.

Do **not** fabricate a no-op interface. If a service has no backup concept, omit `backup` entirely.

---

# `networking` — Private Endpoints

**Intent:** expose the service privately inside the VNet; never on the public internet.

```hcl
variable "networking" {
  type = object({
    subnet_id             = string                                      # subnet for the private endpoint(s)
    private_endpoints     = optional(map(object({                       # which sub-resources to expose privately
                              private_ip_address = optional(string)     # omit for dynamic IP
                            })), {})
    integration_subnet_id = optional(string)                            # delegated subnet — VNet-integrated services only
  })
}
```

**Key design choices:**
- `private_endpoints` is a map keyed by sub-resource name. Leave empty → module uses its default set (Key Vault: `vault`; Storage: `blob`, `file`, …)
- The module validates requested sub-resource keys against the service's supported set — plan fails clearly rather than at apply
- `integration_subnet_id` is for VNet-integrated services (App Service, AKS) that inject into a delegated subnet — distinct from the PE subnet

Output: `private_endpoint_dns` — FQDN + private IP pairs across all endpoints, for external DNS registration.

---

# `encryption` — Customer-Managed Key

**Intent:** encrypt the service's data with a key the team controls, not a Microsoft-managed key.

```hcl
variable "encryption" {
  type = object({
    enabled = optional(bool, false)
    key_id  = optional(string)    # versioned or versionless Key Vault key URI
  })
  default = { enabled = false }
}
```

**Key design choices:**
- Default is `false` — CMK is opt-in; Microsoft-managed keys are the safe baseline
- Accepts both versioned (`…/keys/name/version`) and versionless (`…/keys/name`) URIs — rotation behavior is service-dependent and documented in the module README
- The module parses the URI with string functions — no `data` source, no extra permissions

**Does not apply to:**
- Key Vault — it *is* the key store, not a consumer of it
- AKS, VMs — CMK goes through a Disk Encryption Set, not a key ID; those modules use service-appropriate inputs

---

# `high_availability` — Zone Redundancy

**Intent:** survive a single zone or instance failure within the region.

```hcl
variable "high_availability" {
  type = object({
    enabled = optional(bool, false)
    zones   = optional(list(string))   # only where the service lets you choose zones explicitly
  })
  default = { enabled = false }
}
```

**Key design choices:**
- **No `mode` knob** — the module picks the strongest HA the service supports. A caller cannot accidentally choose a weaker form.
- Default is `false` — HA can be disabled for non-production without breaking the module
- `zones` is only present where the service lets you choose zones explicitly — most services handle zone distribution automatically

| Service | `enabled = false` | `enabled = true` |
|---|---|---|
| Storage Account | LRS | ZRS |
| PostgreSQL Flexible | no HA | ZoneRedundant |
| App Service Plan | single instance | zone balancing |
| AKS | no zones | nodes spread across zones |

Cross-region resilience is `multi_region`, not this interface.

---

# `backup` — Backup & Recovery

**Intent:** protect data. Teams can recover from loss, deletion, or corruption within a defined window.

```hcl
variable "backup" {
  type = object({
    enabled        = optional(bool, false)
    retention_days = optional(number, 7)     # minimum enforced by validation
    geo_redundant  = optional(bool, false)   # replicate backup copy to paired region
    vault_id       = optional(string)        # existing Backup Vault, or null to create one
  })
  default = { enabled = false }
}
```

**Key design choices:**
- `vault_id` handles both backup topologies transparently:
  - `null` → module creates its own Backup Vault, policy, and protected instance
  - set → module uses the provided central vault, creates only policy + protected instance
- `geo_redundant` replicates the *backup copy* to the paired region — different from `multi_region`, which replicates the live service
- Services with built-in backup (PostgreSQL, Cosmos) ignore `vault_id`
- Services with no backup concept (Service Bus, Event Hub) omit this interface entirely

---

# `multi_region` — Cross-Region Resilience

**Intent:** survive a full regional outage with defined RPO/RTO.

```hcl
variable "multi_region" {
  type = object({
    enabled          = optional(bool, false)
    secondary_region = optional(string)
  })
  default = { enabled = false }
}
```

**Key design choices:**
- Only applies to services with a **native** geo-replication primitive

| Service | What `enabled = true` does |
|---|---|
| Storage Account | RA-GZRS |
| Cosmos DB | adds `geo_location` for the secondary |
| PostgreSQL Flexible | read replica in `secondary_region` |
| SQL Database | failover group to `secondary_region` |

- **App Service, AKS, Container Apps:** deploy the module once per region + a global router (Front Door / Traffic Manager) — *not* through this interface
- Failover is an **operational action**, not a Terraform setting. The module sets up the capability; the README documents how failover is triggered and what the RPO/RTO targets are.

---

# Interface Applicability

The service assessment confirms which interfaces apply. Known cases to keep in mind:

| Service | networking | encryption | high_availability | backup | multi_region |
|---|---|---|---|---|---|
| Storage, PostgreSQL, Cosmos, SQL | ✓ | ✓ | ✓ | ✓ | ✓ |
| Service Bus, Event Hub | ✓ (Premium SKU only) | ✓ | ✓ | — | ✓ (built into the service) |
| Key Vault | ✓ | — (it is the key store) | ✓ (built-in, not configurable) | — (soft-delete, not a backup vault) | ✓ (automatic, not configurable) |
| App Service, AKS, Container Apps | ✓ (integration subnet, not PE) | ✓ (via Disk Encryption Set, not key ID) | ✓ (zones + SKU tier) | ✓ (extension or external vault) | ✓ (deploy per region + global router) |
| App Gateway, Front Door | — (public by design) | — | ✓ (zones) | — | ✓ (built-in global routing) |

**Exceptions to remember:**
- AKS private cluster: must register its own Private DNS zone for its API server — the only exception to the DNS rule
- Ingress services (App Gateway, Front Door): exempt from "public network access disabled"
- Service Bus, Event Hub, ACR, Redis: private endpoints require Premium / higher SKU — tie PE creation to a supported SKU and fail clearly at plan
- Compute services (App Service, AKS, Functions): the managed identity is a **public output** — the app uses it to reach other resources. Data services keep it internal.

---

<!-- _paginate: false -->
<!-- _header: '' -->

# Questions?

<br>

**Read more**
- Module Development Lifecycle — TICKET-02
- Tier delivery standards — TICKET-03 to 06
- Module Development Guide — full interface definitions, worked examples, base variables, forbidden configurations

<br>

*Platform team · 2026-06-10*
