
I want to rework the develoment guide to have a complete guide:



## List of interfaces
- Networking: Configure network and private endpoint
- encryption; To enable encryption with CMK
- high_availability: To configure high availability
- backup: to configure backups
- multi-region; To configure multi-region

For the interfaces I want to have a suggestion of variables, since it will be related to each service.

## Design
For designing the modules I want some advice.

Lets take 2 examples to understand design choices:

1. KeyVault:
When deploying the module, I am offering the possibility to users to create keys in it. This means that the service principal deploying the module must have the custom role assigned to it.
    - Should I assign the custom role inside the module or outside it.
    - Should I keep the keys creation inside the module or outside the module with a dedicated custom module

2. PostgreSQL Flexible server
To deploy a PostgreSQL Flexible server, I need to have a Key from a key vault and a managed identity for CMK.
    - Should I create the managed identity inside or outside the module
    - SHould I assign the custom role to the managed identiy inside or outside the module and on which scope

## Constraints
- The service principal used to deploy resources has the Role 'RBAC Access Administrator' with a condition:
    - A whitelist of custom roles
    - Can only do assignments to service principals and managed identities
- For each service we have a custom role per environment. Example:
    - [DEV] Key Vault Operator
    - [SIM] Key Vault Operator
    - [UAT] Key Vault Operator
    - [PRD] Key Vault Operator
- For network interface, we do not register the private endpoitn in the private link DNS Zones


## Objective
- I want to review the variables and their name
- I want to review the interfaces
- When a module is deoloyed I want to track
    - Who deployed it
    - which version of it has been deployed
    - From which repo the module has been deployed
- What should be with the module and what should not
- How to manage assignments

## How to process:
- Start by a brainstorm to get all the required info
- Split the work to small sections/topics
- Ask questions
    - When the questions are answered update this context file
- Propose a high level ideas
- Give you feedbacks on the idea
- Loop to ask questions untill we have an agreement
- detail each section

---

## Decisions Log

### Confirmed
- **Identity:** A module creates its own user-assigned managed identity when it needs one (e.g. PostgreSQL CMK). Modules do not consume identities from a separate layer.
- **Deployment tracking:** Done with resource tags stamped by the module — `deployed_by`, `module_version`, `module_source` — on every resource it creates.

### Confirmed (continued)
- **Role assignments — self-grant rule:** A module grants roles only to identities it created, and only for access its own resources need at create time (bootstrap). Everything else (app-team access, cross-service access) lives in a central assignment layer outside the module. Rationale: deploying a resource should deploy everything it needs to work. Safe in this setup because the SP's ABAC condition caps any assignment to whitelisted custom roles on MIs/SPs only.
- **Bootstrap grant scope:** the specific key (Key Vault key-level RBAC), not the whole vault — least privilege.
- **Custom role lookup:** module builds the role name from the `environment` input (e.g. `[PRD] …`) and resolves it.
- **Key Vault keys — separated:** Key Vault module creates the vault only (control plane). A dedicated keys module creates keys in an existing vault (data plane, needs the custom role). Consuming modules receive a key by ID and never create one.
- **Key Vault topology:** one Key Vault per app per environment (not a central shared vault). App teams hold the `[ENV]` data-plane role for their own vault.

### Forward-looking
- **Managed HSM:** keys may move to a customer-managed HSM in future. Design so the *consumer-facing* encryption interface stays the same (key referenced by ID/URI — works for both Key Vault and Managed HSM). The parts that would swap are the **keys module** (Key Vault key resource → Managed HSM key) and the **grant mechanism** (Azure RBAC → Managed HSM *local* RBAC, which is data-plane and not done via `azurerm_role_assignment`).

### Interface: `encryption` (finalized)
- Shape: `object({ enabled = optional(bool, false), key_id = optional(string) })`.
- Accepts **both** versioned and versionless `key_id`. Parsed internally (regex/split) into `key_vault_uri`, `key_name`, `key_version` — no data source, no extra inputs/permissions.
- `key_version == null` ⇒ versionless ⇒ auto-rotate. Versioned ⇒ pinned (rotation needs an apply).
- Two validations: key_id required when enabled; key_id must match a Key Vault/Managed HSM key URI.
- Services needing AzAPI structured CMK (e.g. AI Foundry) consume the parsed parts. Services that require an explicit version add a service-specific validation to fail fast.
- Every module README carries a CMK rotation-behavior block (versionless supported? behavior when versionless vs versioned).

### Interface: `networking` (finalized)
- Shape: `object({ subnet_id = string, private_ip_address = optional(string) })`.
- Single-field IP model: `private_ip_address` set ⇒ static at that IP; omitted ⇒ dynamic. No boolean toggle (removed the original `static_ip_address_allocation` + `pe_ip` pair — they could express invalid states and the bool name implied an enum). One validation: valid IP when set.
- Module **never** creates a `private_dns_zone_group` (DNS registered externally, per constraint). Exposes `private_endpoint_dns` output (`custom_dns_configs`: FQDN + IP pairs) for the external DNS process.
- `subresource_names` / `member_name` hardcoded per service (`local.pe_subresource`), not caller-supplied.
- Note: renaming from the existing definition is a breaking change (MAJOR bump, consumers update tfvars).

### Interface: `high_availability` (finalized) — Silver
- Shape: `object({ enabled = optional(bool, false), zones = optional(list(string)) })`.
- **Intent, not mechanism:** `enabled = true` means "give me the strongest zonal HA this service supports." The module maps it per service (Storage→ZRS, PostgreSQL→ZoneRedundant, App Service→zone balancing, AKS→zones). No `mode` field — the module encodes the best choice; teams can't pick a weaker shape.
- Single-region only. Geo-redundancy / replicas belong to `multi_region` (Platinum).
- `zones` is an optional override for the few services that let you choose AZs.

### Interface: `backup` (finalized) — Gold
- Shape: `object({ enabled = optional(bool, false), retention_days = optional(number, 7), geo_redundant = optional(bool, false), vault_id = optional(string) })`.
- `geo_redundant` stays here (protects the backup copy; a Gold concern, distinct from running in two regions). Warn in README: for some services (PostgreSQL) it is create-time only.
- **Vault ownership via optional `vault_id`** — one uniform interface, behavior adapts: built-in-backup services ignore it; vault-based services create their own Backup Vault when `vault_id` is null, or use the central vault when it is set. Avoids per-service interface divergence.
- RBAC follows the self-grant rule automatically: module-created vault ⇒ module self-grants the vault MI a role on the source resource (bootstrap); central vault ⇒ that grant + SP write access live in the central layer.

### Interface: `multi_region` (finalized) — Platinum
- Shape: `object({ enabled = optional(bool, false), secondary_region = optional(string) })`.
- Covers **intrinsic** geo-replication only (Storage RA-GZRS, Cosmos geo_location, PostgreSQL read replica, SQL failover group). The secondary **inherits the primary's HA posture** — no `secondary_zones` knob (no service consumes a caller-supplied secondary zone list).
- Services with no native primitive (App Service, AKS) do multi-region by **composition**: deploy the module once per region behind a global router (Front Door/Traffic Manager). The module just exports endpoint/FQDN outputs the router needs. Documented in a composition guide, not this interface.
- Distinct from `backup.geo_redundant`: this is a live replica (availability); that is a backup copy (recovery). Both can be on.
- Failover is operational (runbook/automatic), not declarative — module sets up the capability only.

### All five interfaces finalized
`networking`, `encryption` (Bronze) · `high_availability` (Silver) · `backup` (Gold) · `multi_region` (Platinum). Plus supporting: `managed_identity` (mostly internal), `lock`.

### Deployment tracking — tags (finalized)
Every resource gets `tags = merge(var.tags, local.tracking_tags)` (tracking tags win; azurerm has no provider-level default_tags). Five keys, two keys for module identity:

| Tag | Value | Source |
|---|---|---|
| `managed_by` | `terraform` | constant |
| `source_repo` | consumer repo that triggered the deploy | `var.source_repo`, set by the pipeline via `TF_VAR_source_repo` (`$(Build.Repository.Uri)` / `$GITHUB_SERVER_URL/$GITHUB_REPOSITORY`) |
| `module_name` | e.g. `keyvault` | baked-in constant per module |
| `module_version` | e.g. `1.4.2` | `trimspace(file("${path.module}/VERSION"))`; release pipeline writes VERSION before tagging |
| `deployed_by` | pipeline SP **object_id** | `data.azurerm_client_config.current.object_id` |

- `module_name` + `module_version` kept as **two keys** (not `module = name/version`) so Resource Graph can query name and version independently.
- No `deployed_at` timestamp — `timestamp()` causes perpetual tag drift on every apply.
- Dropped the module's-own-repo `module_source`; `source_repo` now means the consumer repo.
- **Pending:** `source_repo` required (guaranteed provenance, breaks ad-hoc local applies) vs optional w/ fallback. Lean: **required**.

### Module layout & worked examples (finalized)
- **Service module** owns: the resource, its own MI, self-grants only, private endpoint (no DNS zone), tracking tags, monitoring/backup config.
- **Keys module** (separate): CMK keys in the app's vault (data plane). Outputs `key_id`.
- **Central assignment layer** (outside modules): app/user access, cross-service grants, deploying-SP data-plane role on the app vault, SP write on central backup vaults.
- Deciding rule for any RBAC: module owns the target identity AND needs the grant at create time ⇒ self-grant inside; else central layer.
- **Key Vault example:** vault module = control plane only (no keys/MI/RBAC). SP→`[ENV] Key Vault Operator` is a central-layer, once-per-vault bootstrap. Keys module makes keys.
- **PostgreSQL+CMK example:** module creates own MI → self-grants `[ENV] Key Vault Crypto User` scoped to the key → creates server with CMK + the MI. One apply, legal under the SP ABAC condition (whitelisted role, MI target, key scope).

### Base variables (finalized)
| Variable | Type | Notes |
|---|---|---|
| `application_code` | string | naming (renamed from `application_id` — avoided AAD app-id clash) |
| `environment` | string | validated `dev/sim/uat/prd`; `upper()` drives the `[ENV] …` role lookup |
| `location` | string | region; keep azurerm's input name |
| `object_index` | string | exactly 3 digits; default `000` ⇒ module generates a random `001–999` (`random_integer` + `format("%03d", …)`) |
| `target_resource_group_name` | string | existing RG, passed in — module never creates the RG (renamed from `target_rg`) |
| `company` | string | **not** part of the resource name — usage TBC (tag? RG convention?) |
| `owner` | string | becomes a tag |
| `tags` | map(string) | business tags |
| `source_repo` | string | tracking; set via `TF_VAR_source_repo` |

- **Name pattern:** `<type>-<application_code>-<environment>-<object_index>` (type baked per module; no company, no region code).
- Module deploys into an existing RG and an existing subnet (both passed in) — it owns neither lifecycle.
- Random-index caveat: 3 digits isn't collision-proof; modules needing globally-unique names add entropy on top.

### Tag model (finalized)
Three tiers merged, authority increasing: `merge(var.tags, governance_tags, tracking_tags)`.
- **Governance tags (required):** `company = var.company`, `owner = var.owner`.
- **Tracking tags (authoritative):** `managed_by`, `source_repo`, `module_name`, `module_version`, `deployed_by` (SP object_id).
- Caller `tags` cannot override governance or tracking tags (merge order).

### Resolved — crypto role
- The PostgreSQL-CMK self-grant uses **`[ENV] Key Vault Operator`** (same role the SP holds, already whitelisted) — no new crypto role introduced.
- **Verify (not a blocker):** confirm `[ENV] Key Vault Operator` includes the key crypto **data actions** (`keys/wrap/action`, `keys/unwrap/action`, `keys/read`). If it is management-only, add them — design is unchanged either way.

### Status: all threads resolved
Design phase complete. `docs/module-development-guide.md` rewritten from this decisions log.

### Applicability review & follow-up edits (post-rewrite)
Pressure-tested the guide against the ~15 most common services. Strong fit for PaaS data/messaging; gaps for compute/ingress/multi-endpoint services. Applied:
- **Interfaces reframed as a shared vocabulary** — a module implements the interfaces that apply and omits the rest (no no-op `backup` on Service Bus, no `encryption` on Key Vault).
- **`networking` generalized** — `private_endpoints` is now a map keyed by sub-resource (Storage needs several) with per-endpoint static IP; added optional `integration_subnet_id` for VNet-integrated services; output aggregates DNS across all endpoints. PE creation is SKU-gated where relevant.
- **Per-service name formatter** added as a required element (`local.name`) — default pass-through; Storage/ACR override to strip hyphens and clamp length.
- **`encryption` applicability note** — N/A for Key Vault; Disk Encryption Set (AKS/VM) uses its own inputs.
- **New "Service Applicability and Exceptions" section** — interface-applicability matrix + known exceptions (AKS private DNS zone, ingress public-by-design, SKU-gated PE, DES CMK, compute identity is a public output).
- **Forbidden-config exceptions** documented (public access for ingress, DNS zone for AKS).

### Interface → tier mapping
- `networking` + `encryption` → Bronze
- `high_availability` → Silver
- `backup` → Gold
- `multi_region` → Platinum
- `managed_identity`, `lock` → supporting interfaces (not tier-gated)