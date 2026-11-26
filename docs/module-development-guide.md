# Terraform Module Development Guide

## Purpose

This guide defines the technical standards for building Azure Terraform modules. Every module follows these standards, whatever its tier. It covers the module boundary (what a module does and does not own), the base variables, the five standard interfaces, identity and role assignments, deployment tracking, and the build pipeline.

---

## Before You Start

A module cannot be built until the security team has finished the service assessment. That review produces two things:

- Usage guidelines for the service
- A custom Azure role for the service, one per environment (for example `[DEV] Key Vault Operator`, `[PRD] Key Vault Operator`)

Do not start Terraform work until both are available.

> See: *Service Assessment Request Process (TICKET-01)*

---

## What a Module Owns — and What It Does Not

A module deploys one service and everything that service needs to work. To keep the boundary clear, some things are deliberately kept **out** of the module.

| Concern | Inside the module | Outside the module |
|---|---|---|
| The service resource | ✓ | |
| Its own managed identity (when needed) | ✓ | |
| Bootstrap role grants to that identity (self-grant rule) | ✓ | |
| Private endpoint(s) | ✓ | |
| Governance and tracking tags | ✓ | |
| Monitoring (from Silver) and backup config | ✓ | |
| Creating keys (CMK) | | Keys module |
| Granting app teams or other services access | | Central assignment layer |
| The resource group and the subnet(s) | | Passed in by the caller |

Two rules make the boundary easy to apply:

- **The module deploys into an existing resource group and subnet(s).** All are passed in (the private-endpoint subnet, and an integration subnet where the service needs one). A module never creates an `azurerm_resource_group`.
- **The self-grant rule** decides every role assignment (see *Identity and Role Assignments*).

---

## Module Structure

Every module follows this file structure:

```
terraform-azure-<service>/
├── main.tf                    # Core resource definitions
├── variables.tf               # All input variable declarations
├── outputs.tf                 # All output declarations
├── versions.tf                # Terraform and provider version constraints
├── VERSION                    # Module version, written by the release pipeline
├── CHANGELOG.md               # Keep a Changelog 1.1.0 — authors add to [Unreleased]
├── .terraform.lock.hcl        # Provider version and checksum pins
└── README.md                  # User guide (kept up to date at each tier)
```

Sub-modules go under a `modules/` directory. Key creation lives in a **separate keys module**, not inside the service module (see *Key Vault example*).

---

## Base Variables

Every module exposes this base set. The resource name is composed from these, so the module enforces the naming convention rather than trusting the caller to follow it.

| Variable | Type | Notes |
|---|---|---|
| `application_code` | `string` | Short application code, used in the name |
| `environment` | `string` | One of `dev`, `sim`, `uat`, `prd` |
| `location` | `string` | Azure region |
| `object_index` | `string` | Exactly 3 digits. `000` means the module generates a random index |
| `target_resource_group_name` | `string` | Existing resource group the module deploys into |
| `company` | `string` | Required governance tag |
| `owner` | `string` | Required governance tag |
| `tags` | `map(string)` | Extra business tags |
| `source_repo` | `string` | Consumer repo that triggered the deploy. Set by the pipeline via `TF_VAR_source_repo` |

Service-specific variables are added on top of the base set and the interfaces. They come from the service assessment.

### Rules

- Every variable has a `description` and a `type`.
- Use `validation` blocks to catch bad input early.
- Do not hardcode environment-specific values (regions, names, IDs).
- Variables that accept secrets or credentials are declared `sensitive = true`.

### `environment`

The environment value drives the custom-role lookup, so it must match the role naming exactly.

```hcl
variable "environment" {
  description = "Environment. Drives the custom-role lookup (e.g. prd -> [PRD] ...)."
  type        = string
  validation {
    condition     = contains(["dev", "sim", "uat", "prd"], var.environment)
    error_message = "environment must be one of: dev, sim, uat, prd."
  }
}
```

### `object_index`

Three digits. When the caller leaves it at `000`, the module generates a random index between `001` and `999`.

```hcl
variable "object_index" {
  description = "3-digit object index. 000 means the module generates a random index."
  type        = string
  default     = "000"
  validation {
    condition     = can(regex("^[0-9]{3}$", var.object_index))
    error_message = "object_index must be exactly 3 digits."
  }
}

resource "random_integer" "index" {
  count = var.object_index == "000" ? 1 : 0
  min   = 1
  max   = 999
}

locals {
  object_index = var.object_index == "000" ? format("%03d", random_integer.index[0].result) : var.object_index
}
```

> A 3-digit random index is not collision-proof. Modules that need globally unique names (for example Storage accounts) add extra entropy on top of it.
>
> `random_integer` requires the `random` provider — declare it in `versions.tf`.

---

## Naming

- Module repository name: `terraform-azure-<service>` (lowercase, hyphens only).
- Resource names are **composed by the module**, not passed in:

  ```
  <type>-<application_code>-<environment>-<object_index>
  ```

  `type` is baked into each module (for example `kv`, `psql`). `company` is **not** part of the name — it is a governance tag.
- Variable and output names: snake_case.

### Per-service name formatter (required)

Azure services have different name rules — Storage accounts allow **no hyphens, ≤24 chars, lowercase alphanumeric, globally unique**; Container Registry is alphanumeric-only. The standard hyphenated pattern cannot be produced for these. So every module exposes a single `local.name`, built in two steps:

```hcl
locals {
  type     = "kv"  # baked per module
  name_raw = "${local.type}-${var.application_code}-${var.environment}-${local.object_index}"

  # Default formatter: pass the standard name through unchanged.
  name = local.name_raw
}
```

Services with naming limits override the formatter to derive a compliant name from the **same inputs** — for example Storage:

```hcl
locals {
  type = "st"
  # No hyphens, lowercase, clamp to 24 chars.
  name = substr(lower(replace("${local.type}${var.application_code}${var.environment}${local.object_index}", "-", "")), 0, 24)
}
```

Every resource uses `local.name`. Modules with no special rules keep the default pass-through; modules with limits implement the formatter. This keeps one naming standard while honouring each service's constraints.

### Migration escape hatch (`name_override`)

Some resources cannot be renamed in place — a Key Vault key is one: changing its name forces a destroy and recreate, and recreating a CMK breaks everything encrypted with it. A module that has to adopt resources created before this standard therefore exposes `name_override`, which pins the exact legacy name and skips the composed name entirely.

This is the one sanctioned exception to "names are composed, never passed in", and it is narrow:

- It exists only in modules that adopt pre-existing resources. Do not add it by default.
- It defaults to `null`, and new resources never set it — they get the convention.
- The module README documents the migration procedure (`moved` / `import`, and which other attributes force replacement).

Everything else — tags, validation, tracking — still applies to a migrated resource.

---

## The Five Standard Interfaces

The five interfaces are a **shared vocabulary**. A module implements the interfaces that **apply to its service**, using these exact names and shapes, and omits the ones that do not. Do not fabricate a no-op interface — a Service Bus module has no `backup`, and a Key Vault module does not CMK-encrypt itself, so those interfaces are simply absent. This keeps every module consistent without forcing meaningless knobs.

The interfaces map onto the delivery tiers: a module gains one interface as it climbs each tier, instead of being rewritten.

| Interface | Tier it unlocks |
|---|---|
| `networking` + `encryption` | Bronze |
| `high_availability` | Silver |
| `backup` | Gold |
| `multi_region` | Platinum |

Each interface describes **intent**. The module translates that intent into the right setting for its own service. This is the value the module adds — the caller asks for "high availability," and the module knows what that means for this service.

> Which interfaces apply, and how each maps to a service, is part of the service assessment. See *Service Applicability and Exceptions* for the known special cases.

### `networking` (Bronze)

The module creates one or more private endpoints. It **never** registers them in a Private DNS zone — DNS is wired externally from the exported output. The interface covers two distinct needs:

- **Private endpoints (inbound):** most services expose one sub-resource (for example Key Vault's `vault`); some expose several (Storage: `blob`, `file`, `queue`, `table`, `dfs`), each needing its own endpoint.
- **Integration subnet (outbound):** VNet-integrated services (App Service, AKS, Container Apps) inject into a *delegated* subnet. This is a different subnet from the private-endpoint subnet.

```hcl
variable "networking" {
  description = <<-EOT
    Private networking. Endpoints are never registered in a Private DNS zone —
    DNS is wired externally from the private_endpoint_dns output.
      - subnet_id: subnet for the private endpoint(s) (app-owned)
      - private_endpoints: which sub-resources to expose privately, keyed by
          sub-resource name, each with an optional static IP. Leave empty and the
          module creates the service's standard set with dynamic IPs. The module
          validates the keys against the sub-resources its service supports.
      - integration_subnet_id: delegated subnet for VNet-integrated services
          (App Service, AKS, Container Apps). Null for PE-only services.
  EOT
  type = object({
    subnet_id = string
    private_endpoints = optional(map(object({
      private_ip_address = optional(string)
    })), {})
    integration_subnet_id = optional(string)
  })

  validation {
    condition = alltrue([
      for pe in values(var.networking.private_endpoints) :
      pe.private_ip_address == null || can(cidrhost("${pe.private_ip_address}/32", 0))
    ])
    error_message = "Each private_endpoints[*].private_ip_address must be a valid IP address."
  }
}
```

The module fans out over the requested sub-resources (defaulting to its standard set), and exports the FQDN/IP pairs across **all** endpoints so the DNS owner can register them:

```hcl
locals {
  # Default to the service's standard sub-resources when the caller passes none.
  pe_targets = length(var.networking.private_endpoints) > 0 ? var.networking.private_endpoints : {
    for s in local.default_subresources : s => { private_ip_address = null }
  }
}

resource "azurerm_private_endpoint" "this" {
  for_each            = local.pe_targets
  name                = "pe-${local.name}-${each.key}"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  subnet_id           = var.networking.subnet_id

  private_service_connection {
    name                           = "psc-${local.name}-${each.key}"
    private_connection_resource_id = <resource_id>
    subresource_names              = [each.key]
    is_manual_connection           = false
  }

  dynamic "ip_configuration" {
    for_each = each.value.private_ip_address != null ? [1] : []
    content {
      name               = "ipconfig-${each.key}"
      private_ip_address = each.value.private_ip_address
      subresource_name   = each.key
      member_name        = each.key
    }
  }
  # No private_dns_zone_group — DNS is registered externally.
}

output "private_endpoint_dns" {
  description = "FQDN + private IP pairs for external Private DNS registration, across all endpoints."
  value       = flatten([for pe in azurerm_private_endpoint.this : pe.custom_dns_configs])
}
```

`local.default_subresources` is hardcoded per module (Key Vault: `["vault"]`; Storage: `["blob", "file"]`, etc.). Services that integrate via a delegated subnet wire `var.networking.integration_subnet_id` into their own VNet-integration block instead of (or alongside) a private endpoint.

> Private Endpoint support is SKU-gated on some services (Service Bus, Event Hub, ACR, Redis). The module couples endpoint creation to a supported SKU, or validates the SKU, so a deploy fails clearly rather than at apply time. See *Service Applicability and Exceptions*.

### `encryption` (Bronze)

Customer-managed key (CMK) encryption. The key is created by the keys module and passed in by ID. The module parses the ID into its parts with string functions — no data source and no extra permissions are needed.

The interface carries the key in **two forms**, because Azure needs both and neither can be derived from the other:

- `key_id` — the **data-plane URI**. This is what the service resource's `customer_managed_key` block takes.
- `key_resource_id` — the **ARM resource ID** of the same key. This is what a role assignment scopes to. `azurerm_role_assignment.scope` rejects a data-plane URI, and the ARM ID cannot be parsed out of the URI because the URI carries no subscription or resource group. Only modules that self-grant on the key need it; modules that do not can leave it out.

```hcl
variable "encryption" {
  description = <<-EOT
    Customer-managed key (CMK) encryption. Leave disabled for Microsoft-managed keys.
    key_id accepts either form:
      - Versionless: https://<vault>.vault.azure.net/keys/<name>           -> key auto-rotates
      - Versioned:   https://<vault>.vault.azure.net/keys/<name>/<version> -> key is pinned
    See this module's README for the service's rotation behavior.

    key_resource_id is the ARM resource ID of the same key
    (/subscriptions/.../providers/Microsoft.KeyVault/vaults/<vault>/keys/<key>),
    from the keys module's key_resource_id output. Required only when this module
    self-grants on the key — a role assignment scope cannot use the URI above.
  EOT
  type = object({
    enabled         = optional(bool, false)
    key_id          = optional(string)
    key_resource_id = optional(string)
  })
  default = { enabled = false }

  validation {
    condition     = !var.encryption.enabled || try(var.encryption.key_id, null) != null
    error_message = "encryption.key_id is required when encryption.enabled is true."
  }
  validation {
    condition = (
      !var.encryption.enabled ||
      can(regex("^https://[^/]+/keys/[^/]+(/[^/]+)?$", var.encryption.key_id))
    )
    error_message = "encryption.key_id must be a Key Vault or Managed HSM key URI (https://<vault>/keys/<name>[/<version>])."
  }

  # Only in modules that self-grant on the key.
  validation {
    condition = (
      !var.encryption.enabled ||
      can(regex("/providers/Microsoft.KeyVault/vaults/[^/]+/keys/[^/]+$", try(var.encryption.key_resource_id, "")))
    )
    error_message = "encryption.key_resource_id must be the ARM resource ID of the key (use the keys module's key_resource_id output)."
  }
}
```

Parsing the key ID into the parts a service may need (for example AI Foundry via AzAPI):

```hcl
locals {
  _key = var.encryption.enabled ? regex(
    "^(?P<vault_uri>https://[^/]+/)keys/(?P<name>[^/]+)(?:/(?P<version>[^/]+))?$",
    var.encryption.key_id
  ) : null

  key_vault_uri = try(local._key.vault_uri, null)
  key_name      = try(local._key.name, null)
  key_version   = try(local._key.version, null)  # null = versionless = auto-rotate
}
```

Each module's README states its CMK rotation behavior, because the service's API sets it, not us:

| Field | Value |
|---|---|
| CMK API | native `customer_managed_key` block / AzAPI `keyVaultProperties` |
| Versionless `key_id` supported? | Yes / No |
| If versionless | Auto-rotates — picks up new key versions on its own |
| If versioned | Pinned — rotation needs a `terraform apply` with a new `key_id` |
| Identity used | The module's own user-assigned managed identity (self-grant) |

> **Future:** keys may move to a Managed HSM. The interface above does not change — both Key Vault and Managed HSM hand out a key by ID. Only the keys module and the grant mechanism change behind it.

> **Applicability:** this interface fits services with a native `customer_managed_key` block that takes a key ID. It does **not** apply to Key Vault (it is the key store), and it does **not** fit services that encrypt through a **Disk Encryption Set** (AKS, VMs) — there the CMK is a separate resource, not a key ID passed in. Such modules implement encryption with their own service-appropriate inputs and omit this interface. See *Service Applicability and Exceptions*.

### `high_availability` (Silver)

Zone-redundant high availability within a single region. When enabled, the module applies the strongest zonal HA the service supports. Cross-region resilience is the `multi_region` interface, not this one.

```hcl
variable "high_availability" {
  description = <<-EOT
    Zone-redundant high availability within a single region. When enabled, the
    module applies the strongest zonal HA the service supports.
      - enabled: turn on zone redundancy
      - zones: optional explicit availability zones (only where the service lets you choose)
  EOT
  type = object({
    enabled = optional(bool, false)
    zones   = optional(list(string))
  })
  default = { enabled = false }
}
```

| Service | `enabled = false` | `enabled = true` |
|---|---|---|
| Storage Account | `LRS` | `ZRS` |
| PostgreSQL Flexible | no HA | `ZoneRedundant` |
| App Service Plan | single instance | zone balancing |
| AKS | no zones | nodes across zones |

There is no `mode` knob on purpose — the module picks the best HA shape so a team cannot accidentally choose a weaker one.

### `backup` (Gold)

Backup and recovery. One interface covers both built-in backup (settings on the resource) and vault-based backup (a Backup Vault plus a policy).

```hcl
variable "backup" {
  description = <<-EOT
    Backup and recovery. When enabled, the module configures the service's backup.
      - enabled: turn on backup
      - retention_days: how long backups are kept (align with the Data Retention Policy)
      - geo_redundant: keep a backup copy in the paired region (where supported)
      - vault_id: for vault-based services, an existing Backup Vault to use.
                  Leave null and the module creates its own. Ignored by services
                  with built-in backup (e.g. PostgreSQL).
  EOT
  type = object({
    enabled        = optional(bool, false)
    retention_days = optional(number, 7)
    geo_redundant  = optional(bool, false)
    vault_id       = optional(string)
  })
  default = { enabled = false }

  validation {
    condition     = !var.backup.enabled || (var.backup.retention_days >= 7 && var.backup.retention_days <= 9999)
    error_message = "backup.retention_days must be between 7 and 9999 when backup is enabled."
  }
}
```

| Service type | `vault_id` | What the module does |
|---|---|---|
| Built-in (PostgreSQL, Cosmos) | ignored | Sets backup on the resource directly |
| Vault-based (Storage, AKS) | `null` | Creates its own Backup Vault, policy, and protected instance |
| Vault-based | set | Uses the central vault — creates only the policy and protected instance |

> `geo_redundant` protects the *backup copy* in the paired region. That is different from running in two regions (`multi_region`). For some services, such as PostgreSQL, `geo_redundant` is set at create time only — note this in the README.

### `multi_region` (Platinum)

Cross-region resilience using the service's native geo-replication. The secondary inherits the primary's HA posture.

```hcl
variable "multi_region" {
  description = <<-EOT
    Cross-region resilience using the service's native geo-replication. The
    secondary inherits the primary's HA posture (high_availability).
    For services with no native multi-region primitive (App Service, AKS, ...),
    deploy the module once per region behind a global router — see the composition
    guide — not through this interface.
      - enabled: turn on cross-region replication
      - secondary_region: the secondary Azure region
  EOT
  type = object({
    enabled          = optional(bool, false)
    secondary_region = optional(string)
  })
  default = { enabled = false }

  validation {
    condition     = !var.multi_region.enabled || var.multi_region.secondary_region != null
    error_message = "multi_region.secondary_region is required when multi_region.enabled is true."
  }
}
```

| Service | `enabled = true` |
|---|---|
| Storage Account | `RA-GZRS` |
| Cosmos DB | add `geo_location` for `secondary_region` |
| PostgreSQL Flexible | read replica in `secondary_region` |
| SQL Database | failover group to `secondary_region` |
| App Service / AKS | **not via this interface** — deploy per region + a global router |

Failover is an operational action (automatic or a runbook), not a Terraform setting. The module sets up the capability; the README says how failover is triggered.

### Supporting interfaces

- `managed_identity` — for data services the identity is mostly internal: the module creates it when needed (for example for CMK). **For compute services (App Service, AKS, Functions, VMs) it is the opposite** — the app uses its identity to reach other resources, so the module exposes it as an output. See *Service Applicability and Exceptions*.
- `lock` — optional resource lock to prevent accidental deletion.

---

## Service Applicability and Exceptions

Not every standard applies to every service. A module implements what fits and follows these known exceptions. The service assessment confirms which apply.

### Which interfaces apply

| Service group | networking | encryption | high_availability | backup | multi_region |
|---|---|---|---|---|---|
| Data / messaging PaaS (Storage, SQL, PostgreSQL, Cosmos, Service Bus, Event Hub, ACR, Redis, Cognitive Services) | ✓ (SKU-gated on some) | ✓ where CMK exists | ✓ | ✓ where backup exists | ✓ intrinsic |
| Key Vault | ✓ | — (it *is* the key store) | built-in | — (soft-delete, not a Backup Vault) | auto |
| Compute / VNet-integrated (App Service, AKS, Container Apps, Functions) | integration subnet + PE | DES, not `key_id` | zones + SKU tier | extension / vault | composition |
| Ingress (App Gateway, Front Door, Load Balancer) | — public by design | — | zones | — | built-in / global |

### Known exceptions

- **AKS private cluster needs a Private DNS zone** for its API server — the one documented exception to "never register in a Private DNS zone." The AKS module manages (or is given) that zone. The rule still holds for every data service.
- **Ingress / public-by-design services** (Application Gateway, Front Door, Load Balancer) are exempt from "public network access disabled" and do not use the `networking` private-endpoint interface — their public frontend is the point.
- **Private Endpoint is SKU-gated** on Service Bus, Event Hub, ACR, and Redis (higher SKUs only). The module ties PE creation to a supported SKU and fails clearly otherwise. Confirm the exact tier per service.
- **CMK via Disk Encryption Set** (AKS, VMs) is a separate resource, not a key ID. Those modules omit the `encryption` interface and encrypt with their own service-appropriate inputs.
- **Managed identity is a public output for compute**, the opposite of the data-service default.
- **Services with no backup concept** (Service Bus, Event Hub) omit the `backup` interface rather than expose a no-op.

---

## Identity and Role Assignments

### The self-grant rule

A module grants a role only when **both** are true:

1. The target identity was **created by this module**, and
2. One of the module's **own resources needs that grant at create time**.

Everything else — granting app teams access, granting one service access to another — lives in the **central assignment layer**, outside the module.

This is safe in our setup because the deploying service principal holds *RBAC Administrator* with a condition: it can only assign whitelisted custom roles, and only to managed identities or service principals. A module therefore cannot assign anything dangerous.

| Assignment | Self-grant? | Where it lives |
|---|---|---|
| Module's MI → custom role on a CMK key | ✓ | Inside the module |
| Module-created Backup Vault MI → role on the source resource | ✓ | Inside the module |
| Deploying SP → `[ENV] Key Vault Operator` on the app vault | ✗ | Central layer (once per vault) |
| App identity → secrets / database access | ✗ | Central layer |
| Service A → Service B access | ✗ | Central layer |

### Custom roles

- Each service has a custom role per environment: `[DEV] …`, `[SIM] …`, `[UAT] …`, `[PRD] …`.
- The module builds the role name from `environment` (for example `upper(var.environment)` → `[PRD] …`) and resolves it.
- A self-grant is scoped as tightly as possible — for a CMK key, on the **specific key**, not the whole vault.
- A scope is always an **ARM resource ID**. For a CMK that is `encryption.key_resource_id` (the keys module's `key_resource_id` output), never the data-plane URI in `encryption.key_id` — `azurerm_role_assignment` rejects it. Use the **versionless** key ID: RBAC applies to the key, not to one version, so a rotation must not invalidate the grant.

```hcl
resource "azurerm_role_assignment" "cmk" {
  count = var.encryption.enabled ? 1 : 0

  scope              = var.encryption.key_resource_id
  role_definition_id = data.azurerm_role_definition.kv_operator.id
  principal_id       = azurerm_user_assigned_identity.this[0].principal_id
}
```

---

## Deployment Tracking

Every module stamps tags on every resource it creates, so we can always tell who deployed it, which module version, and from which repo.

```hcl
data "azurerm_client_config" "current" {}

locals {
  module_name = "keyvault"  # baked-in constant, per module

  governance_tags = {
    company = var.company
    owner   = var.owner
  }

  tracking_tags = {
    managed_by     = "terraform"
    source_repo    = var.source_repo
    module_name    = local.module_name
    module_version = trimspace(file("${path.module}/VERSION"))
    deployed_by    = data.azurerm_client_config.current.object_id
  }

  all_tags = merge(var.tags, local.governance_tags, local.tracking_tags)
}
```

Every resource uses `tags = local.all_tags`.

| Tag | Value |
|---|---|
| `company`, `owner` | Required governance tags |
| `managed_by` | `terraform` |
| `source_repo` | Consumer repo that triggered the deploy |
| `module_name` | The module, for example `keyvault` |
| `module_version` | From the `VERSION` file |
| `deployed_by` | Pipeline service principal `object_id` |

Notes:

- The `merge` order means a caller's `tags` cannot override a governance or tracking tag.
- `module_name` and `module_version` are kept as two tags so Resource Graph can query name and version on their own.
- There is no deploy timestamp tag — `timestamp()` would change on every apply and cause endless drift.

---

## Outputs

- Every output has a `description`.
- Always expose the resource ID.
- Expose what a downstream module is likely to need (for example the resource's identity, its endpoint, and `private_endpoint_dns` for external DNS).
- Outputs that return sensitive values are declared `sensitive = true`.

---

## Forbidden Configurations

These are blocked in every module, either hardcoded or through variable validation:

| Configuration | Reason |
|---|---|
| Public network access enabled | All services use private networking |
| Soft delete disabled (where supported) | Prevents accidental permanent data loss |
| TLS below the minimum approved version | Enforced encryption standard |
| Creating a resource group inside the module | Modules deploy into an existing RG |
| Registering private endpoints in a Private DNS zone | DNS is wired externally |

The service assessment defines any additional forbidden configurations for a service.

> Two of these have documented exceptions: ingress / public-by-design services (Application Gateway, Front Door) are exempt from "public network access disabled," and a private AKS cluster must register a Private DNS zone for its API server. See *Service Applicability and Exceptions*. These are the only exceptions — the rules hold for all data services.

---

## Code Quality

- All resources include the merged `local.all_tags` — except the few Azure resources that do not support tags at all (for example `azurerm_management_lock` and `azurerm_role_assignment`). Not a deviation; the provider has no `tags` argument there.
- Avoid `count` for conditional resources — use `for_each` with a map instead, so adding a second instance later does not renumber the first.
  - `count = <condition> ? 1 : 0` is fine for a **singleton** that is either present or absent and can never become a set (`random_integer.index`, a module's own managed identity, its self-grant). There is no index to churn. Reach for `for_each` as soon as the resource could have more than one instance.
- Do not use `depends_on` unless there is no other way to express the dependency.

---

## Versioning and Changelog

- Use semantic versioning: `MAJOR.MINOR.PATCH`.
- The release pipeline writes the version into the `VERSION` file **before** tagging, so the module can read its own version at runtime. **Authors never edit `VERSION`.**
- Tag every release in source control.
- Breaking changes (including interface or variable renames) increment MAJOR. Before `1.0.0`, a breaking change increments MINOR.
- Pin provider versions with `~>` to allow patch updates only.
- Commit `.terraform.lock.hcl` for reproducible builds.

### Changelog

Every module has a `CHANGELOG.md` in the [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/) format. It is the module's release notes: what a caller reads before moving to a new version.

- **Every change adds an entry under `## [Unreleased]`**, in the same pull request as the change. A pull request that changes the module without touching the changelog fails CI.
- Group entries under these headings, and only these: `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`.
- Write for the caller, not the reviewer: what changed for them, and what they must do. "New optional `monitoring` input" — not "refactored locals".
- **Mark breaking changes.** Start the entry with `**Breaking:**` and link to the upgrade guide in the README. The release pipeline reads this marker to pick a MAJOR bump (MINOR before `1.0.0`).
- Note in-place updates callers will see on plan, such as the `module_version` tag change on every release.
- A tier promotion (for example Bronze → Gold) is a release like any other. Its changelog entry names the new tier and links to the upgrade guide the tier standard requires.

At release, the pipeline:

1. Picks the next version from `[Unreleased]`: any `**Breaking:**` entry → MAJOR, any `Added` / `Changed` / `Deprecated` / `Removed` → MINOR, only `Fixed` / `Security` → PATCH.
2. Renames `## [Unreleased]` to `## [x.y.z] - YYYY-MM-DD` and adds a new empty `## [Unreleased]` above it.
3. Updates the link references at the bottom of the file.
4. Writes `VERSION`, commits, and tags `vx.y.z`.

```markdown
## [Unreleased]

### Added

- Optional `monitoring` input: diagnostic setting and baseline alerts.

### Changed

- **Breaking:** `sku` renamed to `sku_name`. See *Upgrade guide* in the README.
```

---

## CI Pipeline

Every module passes these steps before it is published or promoted to the next tier.

| Step | Tool | What It Checks |
|---|---|---|
| Format | `terraform fmt -check` | Code is correctly formatted |
| Validation | `terraform validate` | Configuration is valid |
| Linting | `tflint` | Best-practice and provider rules |
| Security scanning | `checkov` | Misconfigurations and policy violations |
| Documentation | `terraform-docs` | README matches current variables and outputs |
| Changelog | diff check | A change to the module adds an entry under `[Unreleased]` in `CHANGELOG.md` |

All steps must pass. A failed step blocks publish.

---

## Worked Examples

### Key Vault

The vault module stays control-plane only. Key creation and the data-plane role live elsewhere.

```
1. KEY VAULT MODULE  (control plane)
   - azurerm_key_vault (RBAC auth mode, purge protection)
   - private endpoint (no DNS zone group)
   - tracking tags
   - no keys, no MI, no role assignments

2. CENTRAL LAYER  (once, when the app's vault is set up)
   - deploying SP        -> [ENV] Key Vault Operator on the vault
   - app identity        -> [ENV] Key Vault Secrets User / Crypto access

3. KEYS MODULE  (data plane, separate, runs later)
   - azurerm_key_vault_key  (relies on the SP already holding the Operator role)
```

The deploying SP does need the data-plane role to create keys — but that grant is a central, once-per-vault step, not something the vault module does. So an empty vault never drags the data-plane role along.

### PostgreSQL Flexible with CMK

The module creates its own identity, self-grants access to the key, then creates the server — in one apply, in the right order.

```
0. KEYS MODULE  (earlier)  -> outputs, for the CMK key in the app's vault:
       key_id          = data-plane URI      (what the server consumes)
       key_resource_id = ARM resource ID     (what the role assignment scopes to)

1. POSTGRESQL MODULE
   a. azurerm_user_assigned_identity        <- module creates its OWN MI
   b. SELF-GRANT: MI -> [ENV] Key Vault Operator, scope = key_resource_id
   c. azurerm_postgresql_flexible_server
        customer_managed_key {
          key_vault_key_id                  = key_id
          primary_user_assigned_identity_id = <the MI from (a)>
        }
   d. private endpoint (no DNS zone), tracking tags

2. CENTRAL LAYER
   - app identity -> database access
```

This is legal under the deploying SP's condition: a whitelisted custom role, assigned to a managed identity, scoped to a single key. Because the identity is created and granted before the server, the CMK check at create time passes.

> The self-grant assigns `[ENV] Key Vault Operator`. Confirm that role includes the key crypto data actions (`keys/wrap/action`, `keys/unwrap/action`, `keys/read`); if it is management-only, add them.

---

## Related Pages

- Service Assessment Request Process *(TICKET-01)*
- Module Development Lifecycle *(TICKET-02)*
- Bronze / Silver / Gold / Platinum Tier Delivery Standards *(TICKET-03 to 06)*
