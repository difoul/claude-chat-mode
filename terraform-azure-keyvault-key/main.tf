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

  # Expiry window applied whenever the key is created. Defaults to the rotation
  # window so version 1 lives exactly as long as every rotated version after it;
  # 365 days when there is no rotation policy to copy.
  rotation_days   = var.rotation.enabled ? tonumber(regex("^P([0-9]+)D$", var.rotation.expire_after)[0]) : null
  expiration_days = coalesce(var.expiration_days, local.rotation_days, 365)

  # Default: every operation the key type supports. EC keys only sign and verify.
  key_opts = var.key_opts != null ? var.key_opts : (
    startswith(var.key_type, "EC")
    ? ["sign", "verify"]
    : ["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"]
  )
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
  key_opts     = local.key_opts

  # Company policy denies any key created or updated without an expiration date
  # (Azure built-in "Key Vault keys should have an expiration date",
  # 152b15f7-8e1f-4c1f-ab71-8c010ba5dbc0, effect Deny). The rotation policy is not
  # enough on its own: the provider creates the key FIRST and sets the rotation
  # policy after, so the create call carries no expiry and gets a 403. The
  # expiry-relative rotation trigger also never fires unless the key itself
  # carries an expiration date.
  #
  # plantimestamp() is deliberate, not an oversight. It re-evaluates on every
  # plan, but the ignore_changes below means only the CREATE call reads it — so
  # the key is always born with a full window ahead of it, on every path that
  # creates one (first apply, forced replacement, -replace, or a key deleted out
  # of band). A value frozen in state would go stale and recreate the key with an
  # expiry already in the past. Do not "fix" this to a static date without also
  # revisiting ignore_changes; the two are a pair.
  expiration_date = timeadd(plantimestamp(), "${local.expiration_days * 24}h")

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
    # expiration_date SEEDS the first version only. After that the rotation
    # policy owns expiry: it stamps `expire_after` on each new version, so the
    # live value moves away from the seed on every rotation. Without this,
    # Terraform would keep pushing the seed date back onto the current version —
    # which by then is in the past — and a key imported from the legacy module
    # (whose expiry we must not touch) would plan a change on every refresh.
    #
    # Consequence: changing `expiration_days` after creation has no effect on an
    # existing key. See "Expiry" in the README.
    ignore_changes = [expiration_date]
  }
}
