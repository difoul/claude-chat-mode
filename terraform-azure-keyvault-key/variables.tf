# ------------------------------------------------------------------------------
# Base variables (shared by every module)
#
# A Key Vault key is a data-plane object that lives inside an existing vault, so
# `location` and `target_resource_group_name` do not apply — the vault already
# owns those. The naming, governance and tracking base variables still apply.
# ------------------------------------------------------------------------------

variable "application_code" {
  description = "Short application code, used to compose the key name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{1,}$", var.application_code))
    error_message = "application_code must be lowercase alphanumeric."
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

variable "name_override" {
  description = <<-EOT
    Escape hatch for migrated keys only. A Key Vault key cannot be renamed, so a
    key imported from the legacy module must keep its original name (e.g.
    `cmk-<app>-<env>-<index>-01`) or Terraform forces a destroy/recreate — which
    breaks everything encrypted with it. When set, this exact name is used and
    the composed naming convention is skipped. Leave null for new keys.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.name_override == null || can(regex("^[a-zA-Z0-9-]{1,127}$", var.name_override))
    error_message = "name_override must be 1-127 characters of letters, digits and dashes."
  }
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
# Target vault
# ------------------------------------------------------------------------------

variable "key_vault_id" {
  description = <<-EOT
    Resource ID of the existing Key Vault to create the key in (the `id` output
    of the terraform-azure-keyvault module). The deploying SP must already hold
    the [ENV] Key Vault Operator role on this vault — that grant is a central,
    once-per-vault step, not something this module performs.
  EOT
  type        = string

  validation {
    condition     = can(regex("/providers/Microsoft.KeyVault/vaults/", var.key_vault_id))
    error_message = "key_vault_id must be a Key Vault resource ID."
  }
}

# ------------------------------------------------------------------------------
# Key configuration
# ------------------------------------------------------------------------------

variable "key_type" {
  description = "Key type. Use the -HSM variants with a premium vault for HSM-backed keys."
  type        = string
  default     = "RSA"

  validation {
    condition     = contains(["RSA", "RSA-HSM", "EC", "EC-HSM"], var.key_type)
    error_message = "key_type must be one of: RSA, RSA-HSM, EC, EC-HSM."
  }
}

variable "key_size" {
  description = "Key size in bits for RSA keys. Ignored for EC keys."
  type        = number
  default     = 3072

  validation {
    condition     = contains([2048, 3072, 4096], var.key_size)
    error_message = "key_size must be one of: 2048, 3072, 4096."
  }
}

variable "curve" {
  description = "Elliptic curve for EC keys. Ignored for RSA keys."
  type        = string
  default     = "P-256"

  validation {
    condition     = contains(["P-256", "P-256K", "P-384", "P-521"], var.curve)
    error_message = "curve must be one of: P-256, P-256K, P-384, P-521."
  }
}

variable "key_opts" {
  description = <<-EOT
    Allowed key operations. Leave null for every operation the key type supports:
      - RSA / RSA-HSM: decrypt, encrypt, sign, unwrapKey, verify, wrapKey
      - EC / EC-HSM:   sign, verify (EC keys cannot encrypt or wrap)
    Set an explicit list to restrict the key — for example ["unwrapKey", "wrapKey"]
    for a key used only as a customer-managed key (CMK).
  EOT
  type        = list(string)
  default     = null

  validation {
    condition = alltrue([
      for o in(var.key_opts == null ? [] : var.key_opts) :
      contains(["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"], o)
    ])
    error_message = "key_opts must be a subset of: decrypt, encrypt, sign, unwrapKey, verify, wrapKey."
  }
}

# ------------------------------------------------------------------------------
# Expiry
# ------------------------------------------------------------------------------

variable "expiration_days" {
  description = <<-EOT
    Days from creation until the FIRST key version expires. The module always
    sets an expiration date: company policy denies the creation of a key without
    one, and the rotation policy alone does not satisfy it (the key is created
    before the policy is applied).

    Defaults to the rotation window (`rotation.expire_after`), so version 1 lives
    exactly as long as every rotated version after it. With rotation disabled
    there is no window to copy, so the default is 365 days.

    Create-time only. Later versions take their expiry from the rotation policy,
    so changing this on an existing key does nothing — see "Expiry" in the README.
  EOT
  type        = number
  default     = null

  validation {
    condition     = var.expiration_days == null || try(var.expiration_days >= 28 && var.expiration_days <= 3650, false)
    error_message = "expiration_days must be a whole number between 28 and 3650."
  }
}

# ------------------------------------------------------------------------------
# Rotation
#
# Prefer auto-rotation: consumers reference the versionless key_id output and the
# service picks up new versions on its own.
# ------------------------------------------------------------------------------

variable "rotation" {
  description = <<-EOT
    Automatic key rotation policy.
      - enabled: turn on automatic rotation
      - expire_after: ISO 8601 duration after which a version expires (e.g. P90D)
      - time_before_expiry: rotate this long before expiry (e.g. P30D)
  EOT
  type = object({
    enabled            = optional(bool, true)
    expire_after       = optional(string, "P90D")
    time_before_expiry = optional(string, "P30D")
  })
  default = {}

  validation {
    condition     = !var.rotation.enabled || try(tonumber(regex("^P([0-9]+)D$", var.rotation.expire_after)[0]) >= 28, false)
    error_message = "rotation.expire_after must be an ISO 8601 duration in whole days of at least P28D (e.g. P90D). Azure's minimum rotation window is 28 days, and the module derives the initial key expiry from this value, so the months/years forms are not accepted."
  }
  validation {
    condition     = !var.rotation.enabled || can(regex("^P", var.rotation.time_before_expiry))
    error_message = "rotation.time_before_expiry must be an ISO 8601 duration (e.g. P30D) when rotation is enabled."
  }
}
