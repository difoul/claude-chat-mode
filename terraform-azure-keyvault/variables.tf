# ------------------------------------------------------------------------------
# Base variables (shared by every module)
# ------------------------------------------------------------------------------

variable "application_code" {
  description = "Short application code, used to compose the resource name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{1,13}$", var.application_code))
    error_message = "application_code must be 1-13 lowercase alphanumeric characters (the composed Key Vault name must stay within 24 characters)."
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
  description = "Azure region the Key Vault is deployed into."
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
# Service-specific variables (Key Vault)
# ------------------------------------------------------------------------------

variable "sku_name" {
  description = "Key Vault SKU. Use premium for HSM-backed keys."
  type        = string
  default     = "standard"

  validation {
    condition     = contains(["standard", "premium"], var.sku_name)
    error_message = "sku_name must be one of: standard, premium."
  }
}

variable "soft_delete_retention_days" {
  description = "How long a soft-deleted vault is recoverable. Soft delete cannot be disabled."
  type        = number
  default     = 90

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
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
          module creates Key Vault's standard set ("vault") with a dynamic IP.
          Key Vault only supports the "vault" sub-resource.
      - integration_subnet_id: unused by Key Vault (PE-only service). Leave null.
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
      for k in keys(var.networking.private_endpoints) : k == "vault"
    ])
    error_message = "Key Vault only supports the \"vault\" sub-resource in private_endpoints."
  }

  validation {
    condition     = var.networking.integration_subnet_id == null
    error_message = "networking.integration_subnet_id does not apply to Key Vault (PE-only service). Leave it null."
  }

  validation {
    condition = alltrue([
      for pe in values(var.networking.private_endpoints) :
      pe.private_ip_address == null || can(cidrhost("${pe.private_ip_address}/32", 0))
    ])
    error_message = "Each private_endpoints[*].private_ip_address must be a valid IP address."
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

# ------------------------------------------------------------------------------
# Monitoring (Silver+) — optional
#
# Key Vault has no backup job to watch (see "Data protection and recovery" in the
# README), so its Gold monitoring replaces the backup-health alerts with a
# deletion alert: losing a key, secret or certificate is the data-loss event for
# this service.
# ------------------------------------------------------------------------------

variable "monitoring" {
  description = <<-EOT
    Diagnostics and alerting. Optional: leave null and the module creates no
    diagnostic setting and no alerts.
      - log_analytics_workspace_id: workspace that receives logs and metrics
      - log_categories: extra resource log categories. AuditEvent is always
          collected, because the deletion alert queries it. The only other
          category is AzurePolicyEvaluationDetails.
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
      saturation = optional(object({
        enabled   = optional(bool, true)
        threshold = optional(number, 75)
        severity  = optional(number, 2)
      }), {})
      deletion = optional(object({
        enabled  = optional(bool, true)
        severity = optional(number, 1)
      }), {})
    }), {})
  })
  default = null

  # Every term is wrapped in try() because Terraform does not short-circuit ||
  # on every supported version: with monitoring = null the later terms must
  # still evaluate without an error.
  validation {
    condition = (
      var.monitoring == null ||
      !try(var.monitoring.alerts.enabled, true) ||
      try(var.monitoring.action_group_id, null) != null
    )
    error_message = "monitoring.action_group_id is required when alerts are enabled."
  }

  validation {
    condition = alltrue([
      for c in try(var.monitoring.log_categories, []) :
      contains(["AuditEvent", "AzurePolicyEvaluationDetails"], c)
    ])
    error_message = "Supported Key Vault log categories: AuditEvent, AzurePolicyEvaluationDetails."
  }

  validation {
    condition = alltrue([
      for s in [
        try(var.monitoring.alerts.availability.severity, 1),
        try(var.monitoring.alerts.latency.severity, 2),
        try(var.monitoring.alerts.saturation.severity, 2),
        try(var.monitoring.alerts.deletion.severity, 1),
      ] : s >= 0 && s <= 4
    ])
    error_message = "Alert severities must be between 0 and 4."
  }

  validation {
    condition = (
      try(var.monitoring.alerts.saturation.threshold, 75) > 0 &&
      try(var.monitoring.alerts.saturation.threshold, 75) <= 100 &&
      try(var.monitoring.alerts.availability.threshold, 99) > 0 &&
      try(var.monitoring.alerts.availability.threshold, 99) <= 100
    )
    error_message = "monitoring.alerts availability and saturation thresholds are percentages (0-100]."
  }
}
