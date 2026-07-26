data "azurerm_client_config" "current" {}

# ------------------------------------------------------------------------------
# Naming, tagging and derived locals
# ------------------------------------------------------------------------------

resource "random_integer" "index" {
  count = var.name_override == null && var.object_index == "000" ? 1 : 0
  min   = 1
  max   = 999
}

locals {
  type        = "key"          # baked per module
  module_name = "keyvault-key" # baked per module

  # No random index is generated when name_override pins the name, so guard on
  # the same condition as the resource rather than swallowing the missing
  # instance with try() — a refactor could otherwise silently compose "000".
  object_index = (
    var.name_override == null && var.object_index == "000"
    ? format("%03d", random_integer.index[0].result)
    : var.object_index
  )

  # name_override is a migration-only escape hatch: keys imported from the
  # legacy module keep their original name (a key cannot be renamed in place).
  name = coalesce(var.name_override, "${local.type}-${var.application_code}-${var.environment}-${local.object_index}")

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

  # merge order: a caller's tags cannot override a governance or tracking tag.
  all_tags = merge(var.tags, local.governance_tags, local.tracking_tags)
}

# ------------------------------------------------------------------------------
# Key Vault key (data plane)
#
# Relies on the deploying SP already holding [ENV] Key Vault Operator on the
# vault (granted by the central layer). This module creates no identity and no
# role assignment.
# ------------------------------------------------------------------------------

resource "azurerm_key_vault_key" "this" {
  name         = local.name
  key_vault_id = var.key_vault_id
  key_type     = var.key_type
  key_size     = startswith(var.key_type, "RSA") ? var.key_size : null
  curve        = startswith(var.key_type, "EC") ? var.curve : null
  key_opts     = var.key_opts

  dynamic "rotation_policy" {
    for_each = var.rotation.enabled ? [var.rotation] : []
    content {
      expire_after         = rotation_policy.value.expire_after
      notify_before_expiry = rotation_policy.value.time_before_expiry

      automatic {
        time_before_expiry = rotation_policy.value.time_before_expiry
      }
    }
  }

  tags = local.all_tags

  lifecycle {
    # Expiry is owned by the rotation policy, which stamps `expire_after` on
    # each key version — so the live key always carries an expiration_date this
    # config never sets. Without this, plan tries to remove it, and removing
    # expiration_date is a FORCE-NEW on azurerm_key_vault_key: every refresh
    # after the first rotation (and every key imported from the legacy module)
    # would plan a destroy/recreate.
    ignore_changes = [expiration_date]
  }
}
