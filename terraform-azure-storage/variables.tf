# ------------------------------------------------------------------------------
# Base variables (shared by every module)
# ------------------------------------------------------------------------------

variable "application_code" {
  description = "Short application code, used to compose the storage account name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{1,16}$", var.application_code))
    error_message = "application_code must be 1-16 lowercase alphanumeric characters (storage account names allow no hyphens and cap at 24 characters)."
  }
}

variable "environment" {
  description = "Environment. Drives the custom-role lookup (e.g. prd -> [PRD] ...)."
  type        = string

  validation {
    condition     = contains(["dev", "sim", "uat", "prd"], var.environment)
    error_message = "environment must be one of: dev, sim, uat, prd."
  }
}

variable "location" {
  description = "Azure region the storage account is deployed into."
  type        = string
}

variable "object_index" {
  description = "3-digit object index. 000 means the module generates a random index."
  type        = string
  default     = "000"

  validation {
    condition     = can(regex("^[0-9]{3}$", var.object_index))
    error_message = "object_index must be exactly 3 digits."
  }
}

variable "target_resource_group_name" {
  description = "Existing resource group the module deploys into. The module never creates a resource group."
  type        = string
}

variable "company" {
  description = "Required governance tag."
  type        = string
}

variable "owner" {
  description = "Required governance tag."
  type        = string
}

variable "tags" {
  description = "Extra business tags. Cannot override governance or tracking tags."
  type        = map(string)
  default     = {}
}

variable "source_repo" {
  description = "Consumer repo that triggered the deploy. Set by the pipeline via TF_VAR_source_repo."
  type        = string
}

# ------------------------------------------------------------------------------
# Service-specific variables (Storage)
# ------------------------------------------------------------------------------

variable "random_name_suffix" {
  description = <<-EOT
    Append a 4-character random suffix to the account name.

    Storage account names are globally unique across all of Azure, and the 3-digit
    object_index is not collision-proof. Leave this false so the name follows the
    naming convention exactly; turn it on only if creation fails with
    StorageAccountAlreadyTaken.

    Enabling this on an account that already exists renames it, and a storage
    account cannot be renamed — Terraform would destroy and recreate it. Only flip
    it before the account is first created.
  EOT
  type        = bool
  default     = false
}

variable "access_tier" {
  description = "Default access tier for blob data."
  type        = string
  default     = "Hot"

  validation {
    condition     = contains(["Hot", "Cool", "Cold"], var.access_tier)
    error_message = "access_tier must be one of: Hot, Cool, Cold."
  }
}

variable "blob_soft_delete_days" {
  description = <<-EOT
    Days a deleted blob stays recoverable. Soft delete cannot be disabled.
    When backup is enabled, point-in-time restore is configured one day below this
    value, so it must be at least 2.
  EOT
  type        = number
  default     = 7

  validation {
    condition     = var.blob_soft_delete_days >= 1 && var.blob_soft_delete_days <= 365
    error_message = "blob_soft_delete_days must be between 1 and 365."
  }
}

variable "container_soft_delete_days" {
  description = "Days a deleted container stays recoverable. Soft delete cannot be disabled."
  type        = number
  default     = 7

  validation {
    condition     = var.container_soft_delete_days >= 1 && var.container_soft_delete_days <= 365
    error_message = "container_soft_delete_days must be between 1 and 365."
  }
}

variable "backup_operator_role_name" {
  description = <<-EOT
    Role granted to the Backup Vault's managed identity on this storage account so
    it can take backups. Defaults to the Azure built-in role.

    The deploying service principal may only assign whitelisted custom roles. If
    the built-in role is not whitelisted, point this at the equivalent custom role
    (for example "[PRD] Storage Backup Operator"). Confirm with the platform team.
  EOT
  type        = string
  default     = "Storage Account Backup Contributor"
}

# ------------------------------------------------------------------------------
# Standard interface: networking (Bronze)
# ------------------------------------------------------------------------------

variable "networking" {
  description = <<-EOT
    Private networking. Endpoints are never registered in a Private DNS zone —
    DNS is wired externally from the private_endpoint_dns output.
      - subnet_id: subnet for the private endpoint(s) (app-owned)
      - private_endpoints: which sub-resources to expose privately, keyed by
          sub-resource name, each with an optional static IP. Leave empty and the
          module creates blob + file with dynamic IPs.
      - integration_subnet_id: unused by Storage (PE-only service). Leave null.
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
      for k in keys(var.networking.private_endpoints) : contains([
        "blob", "blob_secondary",
        "file", "file_secondary",
        "queue", "queue_secondary",
        "table", "table_secondary",
        "web", "web_secondary",
        "dfs", "dfs_secondary",
      ], k)
    ])
    error_message = "Supported private endpoint sub-resources: blob, file, queue, table, web, dfs (and their _secondary variants)."
  }

  validation {
    condition = (
      !contains(keys(var.networking.private_endpoints), "dfs") ||
      contains(keys(var.networking.private_endpoints), "blob")
    )
    error_message = "Requesting the dfs sub-resource also requires blob — Azure redirects some Data Lake operations to the blob endpoint."
  }

  validation {
    condition = alltrue([
      for pe in values(var.networking.private_endpoints) :
      pe.private_ip_address == null || can(cidrhost("${pe.private_ip_address}/32", 0))
    ])
    error_message = "Each private_endpoints[*].private_ip_address must be a valid IP address."
  }

  validation {
    condition     = var.networking.integration_subnet_id == null
    error_message = "networking.integration_subnet_id does not apply to Storage (PE-only service). Leave it null."
  }
}

# ------------------------------------------------------------------------------
# Standard interface: encryption (Bronze)
# ------------------------------------------------------------------------------

variable "encryption" {
  description = <<-EOT
    Customer-managed key (CMK) encryption. Leave disabled for Microsoft-managed keys.
    key_id accepts either form:
      - Versionless: https://<vault>.vault.azure.net/keys/<name>           -> key auto-rotates
      - Versioned:   https://<vault>.vault.azure.net/keys/<name>/<version> -> key is pinned

    key_resource_id is the ARM resource ID of the same key
    (/subscriptions/.../providers/Microsoft.KeyVault/vaults/<vault>/keys/<key>),
    from the keys module's key_resource_id output. Required here because this
    module self-grants on the key — a role assignment scope cannot use the URI.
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

  validation {
    condition = (
      !var.encryption.enabled ||
      can(regex("/providers/Microsoft.KeyVault/vaults/[^/]+/keys/[^/]+$", try(var.encryption.key_resource_id, "")))
    )
    error_message = "encryption.key_resource_id must be the ARM resource ID of the key (use the keys module's key_resource_id output)."
  }
}

# ------------------------------------------------------------------------------
# Standard interface: high_availability (Silver)
# ------------------------------------------------------------------------------

variable "high_availability" {
  description = <<-EOT
    Zone-redundant high availability within a single region.
      - enabled: false -> LRS, true -> ZRS
      - zones: not supported by Storage (Azure places the replicas). Leave null.

    Azure forces a new storage account when replication moves between the LRS
    family and the ZRS family. Decide this before the first apply — flipping it
    later destroys and recreates the account.
  EOT
  type = object({
    enabled = optional(bool, false)
    zones   = optional(list(string))
  })
  default = { enabled = false }

  validation {
    condition     = try(var.high_availability.zones, null) == null
    error_message = "high_availability.zones does not apply to Storage — Azure chooses the zones. Leave it null."
  }
}

# ------------------------------------------------------------------------------
# Monitoring (Silver)
# ------------------------------------------------------------------------------

variable "monitoring" {
  description = <<-EOT
    Diagnostics and alerting. Required from Silver.
      - log_analytics_workspace_id: workspace that receives logs and metrics
      - log_categories: blob service log categories. Empty means the module's
          default set (StorageRead, StorageWrite, StorageDelete).
      - action_group_id: shared action group every alert notifies
      - alerts: per-alert enablement, thresholds and severities
  EOT
  type = object({
    log_analytics_workspace_id = string
    log_categories             = optional(list(string), [])
    action_group_id            = optional(string)
    alerts = optional(object({
      enabled = optional(bool, true)
      availability = optional(object({
        enabled   = optional(bool, true)
        threshold = optional(number, 99)
        severity  = optional(number, 1)
      }), {})
      latency = optional(object({
        enabled   = optional(bool, true)
        threshold = optional(number, 1000)
        severity  = optional(number, 2)
      }), {})
      backup_failed = optional(object({
        enabled  = optional(bool, true)
        severity = optional(number, 1)
      }), {})
      backup_rpo = optional(object({
        enabled      = optional(bool, true)
        window_hours = optional(number, 24)
        severity     = optional(number, 1)
      }), {})
      # window_hours is restricted to the values Azure Monitor can express as an
      # alert window: 1 -> PT1H, 6 -> PT6H, 24 -> P1D, 48 -> P2D. There is no
      # 12-hour window duration.
    }), {})
  })

  validation {
    condition     = !try(var.monitoring.alerts.enabled, true) || try(var.monitoring.action_group_id, null) != null
    error_message = "monitoring.action_group_id is required when alerts are enabled."
  }

  validation {
    condition     = contains([1, 6, 24, 48], try(var.monitoring.alerts.backup_rpo.window_hours, 24))
    error_message = "monitoring.alerts.backup_rpo.window_hours must be one of: 1, 6, 24, 48 — Azure Monitor has no 12-hour alert window."
  }
}

# ------------------------------------------------------------------------------
# Standard interface: backup (Gold)
# ------------------------------------------------------------------------------

variable "backup" {
  description = <<-EOT
    Backup and recovery, via Azure Backup operational backup for blobs.
      - enabled: turn on backup (on by default at Gold)
      - retention_days: how long backups are kept (align with the Data Retention Policy)
      - geo_redundant: store the backup copy in the paired region. This is the
          Backup Vault's redundancy, not the storage account's replication.
      - vault_id: an existing Backup Vault to use. Leave null and the module
          creates its own.

    When you pass an existing vault, the module does not grant that vault's
    identity access to this account — it did not create that identity, so the
    central assignment layer owns the grant.
  EOT
  type = object({
    enabled        = optional(bool, true)
    retention_days = optional(number, 30)
    geo_redundant  = optional(bool, false)
    vault_id       = optional(string)
  })
  default = {}

  validation {
    condition     = !var.backup.enabled || (var.backup.retention_days >= 7 && var.backup.retention_days <= 360)
    error_message = "backup.retention_days must be between 7 and 360 when backup is enabled (Azure Backup operational retention for blobs caps at 360 days)."
  }
}

# ------------------------------------------------------------------------------
# Supporting interface: lock
# ------------------------------------------------------------------------------

variable "lock" {
  description = <<-EOT
    Optional resource lock to prevent accidental deletion.
      - enabled: create the management lock
      - level: CanNotDelete or ReadOnly
  EOT
  type = object({
    enabled = optional(bool, false)
    level   = optional(string, "CanNotDelete")
  })
  default = { enabled = false }

  validation {
    condition     = contains(["CanNotDelete", "ReadOnly"], var.lock.level)
    error_message = "lock.level must be one of: CanNotDelete, ReadOnly."
  }
}
