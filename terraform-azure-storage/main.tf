data "azurerm_client_config" "current" {}

# ------------------------------------------------------------------------------
# Naming, tagging and derived locals
# ------------------------------------------------------------------------------

resource "random_integer" "index" {
  count = var.object_index == "000" ? 1 : 0
  min   = 1
  max   = 999
}

# Opt-in entropy for the global uniqueness of the account name. Keepers tie the
# value to the composed name, so it only changes when the name would change anyway.
resource "random_string" "suffix" {
  count   = var.random_name_suffix ? 1 : 0
  length  = 4
  lower   = true
  upper   = false
  numeric = true
  special = false

  keepers = {
    name = "${var.application_code}-${var.environment}-${local.object_index}"
  }
}

locals {
  type        = "st"      # baked per module
  module_name = "storage" # baked per module

  object_index = var.object_index == "000" ? format("%03d", random_integer.index[0].result) : var.object_index

  suffix = var.random_name_suffix ? random_string.suffix[0].result : ""

  # Storage accounts allow no hyphens, lowercase alphanumeric only, max 24 chars.
  # The character set is guaranteed by the validations on application_code,
  # environment and object_index, so the parts concatenate directly.
  #
  # Deliberately not clamped with substr(): truncating would silently produce a
  # name the caller did not ask for, and two different application codes could
  # truncate to the same account. The precondition below fails the plan instead.
  name = "${local.type}${var.application_code}${var.environment}${local.object_index}${local.suffix}"

  # The random index and the random suffix are unknown at plan time, so
  # length(local.name) would be unknown too and the precondition below would not
  # be checked until apply. Their lengths are fixed, so the budget is computed
  # from known values and the caller finds out at plan.
  name_length = length(local.type) + length(var.application_code) + length(var.environment) + 3 + (var.random_name_suffix ? 4 : 0)

  # Storage exposes one sub-resource per service. blob + file is the standard set.
  default_subresources = ["blob", "file"]
  pe_targets = length(var.networking.private_endpoints) > 0 ? var.networking.private_endpoints : {
    for s in local.default_subresources : s => { private_ip_address = null }
  }

  # false -> LRS, true -> ZRS. Moving between the two families forces a new account.
  account_replication_type = var.high_availability.enabled ? "ZRS" : "LRS"

  # Backup Vault redundancy follows the backup interface, not the account's.
  backup_vault_redundancy = (
    var.backup.geo_redundant ? "GeoRedundant" :
    var.high_availability.enabled ? "ZoneRedundant" : "LocallyRedundant"
  )

  # The module creates its own vault unless the caller supplies a central one.
  create_backup_vault = var.backup.enabled && var.backup.vault_id == null
  backup_vault_id     = var.backup.enabled ? coalesce(var.backup.vault_id, one(azurerm_data_protection_backup_vault.this[*].id)) : null

  blob_log_categories = length(var.monitoring.log_categories) > 0 ? var.monitoring.log_categories : [
    "StorageRead", "StorageWrite", "StorageDelete",
  ]

  alerts_enabled = try(var.monitoring.alerts.enabled, true)

  # Azure Monitor accepts only a fixed set of window durations — PT12H and PT24H
  # are not among them, so hours are mapped rather than interpolated.
  rpo_window_duration = {
    1  = "PT1H"
    6  = "PT6H"
    24 = "P1D"
    48 = "P2D"
  }[try(var.monitoring.alerts.backup_rpo.window_hours, 24)]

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
# Customer-managed key: own identity + self-grant on the key
#
# Storage requires a user-assigned identity for CMK, so the module creates one and
# grants it on the key before the account exists. Both are singletons — present or
# absent — so count is the right shape here.
# ------------------------------------------------------------------------------

data "azurerm_role_definition" "kv_operator" {
  count = var.encryption.enabled ? 1 : 0
  name  = "[${upper(var.environment)}] Key Vault Operator"
}

resource "azurerm_user_assigned_identity" "cmk" {
  count               = var.encryption.enabled ? 1 : 0
  name                = "id-${local.name}"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  tags                = local.all_tags
}

resource "azurerm_role_assignment" "cmk" {
  count = var.encryption.enabled ? 1 : 0

  # An ARM resource ID — the data-plane URI in encryption.key_id is not accepted.
  scope              = var.encryption.key_resource_id
  role_definition_id = data.azurerm_role_definition.kv_operator[0].id
  principal_id       = azurerm_user_assigned_identity.cmk[0].principal_id
}

# ------------------------------------------------------------------------------
# Storage account
# ------------------------------------------------------------------------------

resource "azurerm_storage_account" "this" {
  name                = local.name
  location            = var.location
  resource_group_name = var.target_resource_group_name

  # GPv2 Standard: required for private endpoints and CMK, and the only shape
  # this module supports. Premium and the specialised kinds are out of scope.
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = local.account_replication_type
  access_tier              = var.access_tier

  # Forbidden configurations, enforced here rather than exposed as knobs.
  public_network_access_enabled    = false
  min_tls_version                  = "TLS1_2"
  https_traffic_only_enabled       = true
  allow_nested_items_to_be_public  = false
  shared_access_key_enabled        = false
  cross_tenant_replication_enabled = false

  # Create-time only: a second layer of platform encryption cannot be added later.
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }

  dynamic "identity" {
    for_each = var.encryption.enabled ? [1] : []
    content {
      type         = "UserAssigned"
      identity_ids = [azurerm_user_assigned_identity.cmk[0].id]
    }
  }

  dynamic "customer_managed_key" {
    for_each = var.encryption.enabled ? [1] : []
    content {
      key_vault_key_id          = var.encryption.key_id
      user_assigned_identity_id = azurerm_user_assigned_identity.cmk[0].id
    }
  }

  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true

    delete_retention_policy {
      days = var.blob_soft_delete_days
    }

    container_delete_retention_policy {
      days = var.container_soft_delete_days
    }

    # Point-in-time restore, required at Gold where the service supports it.
    # Azure requires the restore window to be shorter than blob soft delete.
    dynamic "restore_policy" {
      for_each = var.backup.enabled ? [1] : []
      content {
        days = var.blob_soft_delete_days - 1
      }
    }
  }

  tags = local.all_tags

  # The account references the identity, but nothing ties it to the role
  # assignment — without this Terraform can create the account before the grant
  # lands and the CMK check fails. There is no way to express this implicitly.
  depends_on = [azurerm_role_assignment.cmk]

  lifecycle {
    precondition {
      condition     = local.name_length >= 3 && local.name_length <= 24
      error_message = "Composed storage account name is ${local.name_length} characters; it must be 3-24. Shorten application_code — with random_name_suffix on it may be at most ${24 - 2 - 3 - 3 - 4} characters, otherwise ${24 - 2 - 3 - 3}."
    }

    precondition {
      condition     = !var.backup.enabled || var.blob_soft_delete_days >= 2
      error_message = "blob_soft_delete_days must be at least 2 when backup is enabled — point-in-time restore is configured one day below it."
    }
  }
}

# ------------------------------------------------------------------------------
# Private endpoint(s) — no Private DNS zone group; DNS is wired externally.
# ------------------------------------------------------------------------------

resource "azurerm_private_endpoint" "this" {
  for_each            = local.pe_targets
  name                = "pe-${local.name}-${each.key}"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  subnet_id           = var.networking.subnet_id

  private_service_connection {
    name                           = "psc-${local.name}-${each.key}"
    private_connection_resource_id = azurerm_storage_account.this.id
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

  tags = local.all_tags
  # No private_dns_zone_group — DNS is registered externally from the
  # private_endpoint_dns output.
}

# ------------------------------------------------------------------------------
# Diagnostic settings
#
# The account itself emits metrics only; the read/write/delete logs live on the
# blob service, which is a separate diagnostic target.
# ------------------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "account" {
  name                       = "diag-${local.name}"
  target_resource_id         = azurerm_storage_account.this.id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id

  enabled_metric {
    category = "Transaction"
  }

  enabled_metric {
    category = "Capacity"
  }
}

resource "azurerm_monitor_diagnostic_setting" "blob" {
  name                       = "diag-${local.name}-blob"
  target_resource_id         = "${azurerm_storage_account.this.id}/blobServices/default"
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = toset(local.blob_log_categories)
    content {
      category = enabled_log.value
    }
  }

  enabled_metric {
    category = "Transaction"
  }
}

# ------------------------------------------------------------------------------
# Baseline alerts (Silver)
# ------------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "availability" {
  count = local.alerts_enabled && try(var.monitoring.alerts.availability.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-availability"
  resource_group_name = var.target_resource_group_name
  scopes              = [azurerm_storage_account.this.id]
  description         = "Storage account availability dropped below the agreed threshold."
  severity            = try(var.monitoring.alerts.availability.severity, 1)
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "Availability"
    aggregation      = "Average"
    operator         = "LessThan"
    threshold        = try(var.monitoring.alerts.availability.threshold, 99)
  }

  action {
    action_group_id = var.monitoring.action_group_id
  }

  tags = local.all_tags
}

resource "azurerm_monitor_metric_alert" "latency" {
  count = local.alerts_enabled && try(var.monitoring.alerts.latency.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-latency"
  resource_group_name = var.target_resource_group_name
  scopes              = [azurerm_storage_account.this.id]
  description         = "End-to-end latency of successful requests exceeded the agreed threshold."
  severity            = try(var.monitoring.alerts.latency.severity, 2)
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "SuccessE2ELatency"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = try(var.monitoring.alerts.latency.threshold, 1000)
  }

  action {
    action_group_id = var.monitoring.action_group_id
  }

  tags = local.all_tags
}

# ------------------------------------------------------------------------------
# Backup (Gold) — operational backup for blobs
#
# Self-grant: the module created the Backup Vault's identity, and that identity
# needs access to this account before the protected instance can be created. When
# the caller supplies a central vault, the grant belongs to the central layer.
# ------------------------------------------------------------------------------

resource "azurerm_data_protection_backup_vault" "this" {
  count = local.create_backup_vault ? 1 : 0

  name                = "bvault-${local.name}"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  datastore_type      = "VaultStore"
  redundancy          = local.backup_vault_redundancy

  soft_delete                = "On"
  retention_duration_in_days = 14

  identity {
    type = "SystemAssigned"
  }

  tags = local.all_tags
}

resource "azurerm_role_assignment" "backup" {
  count = local.create_backup_vault ? 1 : 0

  scope                = azurerm_storage_account.this.id
  role_definition_name = var.backup_operator_role_name
  principal_id         = azurerm_data_protection_backup_vault.this[0].identity[0].principal_id
}

resource "azurerm_data_protection_backup_policy_blob_storage" "this" {
  count = var.backup.enabled ? 1 : 0

  name                                   = "bkpol-${local.name}"
  vault_id                               = local.backup_vault_id
  operational_default_retention_duration = "P${var.backup.retention_days}D"
}

resource "azurerm_data_protection_backup_instance_blob_storage" "this" {
  count = var.backup.enabled ? 1 : 0

  name               = "bkinst-${local.name}"
  location           = var.location
  vault_id           = local.backup_vault_id
  storage_account_id = azurerm_storage_account.this.id
  backup_policy_id   = azurerm_data_protection_backup_policy_blob_storage.this[0].id

  # The vault's identity must hold its role before it can protect the account.
  depends_on = [azurerm_role_assignment.backup]
}

# Backup job logs have to reach the workspace before the health alerts below can
# query them.
resource "azurerm_monitor_diagnostic_setting" "backup_vault" {
  count = local.create_backup_vault ? 1 : 0

  name                       = "diag-bvault-${local.name}"
  target_resource_id         = azurerm_data_protection_backup_vault.this[0].id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}

# ------------------------------------------------------------------------------
# Backup health alerts (Gold)
#
# skip_query_validation is on because AddonAzureBackupJobs does not exist in a
# fresh workspace until the first backup job reports, and validation would fail
# the apply.
# ------------------------------------------------------------------------------

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "backup_failed" {
  count = var.backup.enabled && local.alerts_enabled && try(var.monitoring.alerts.backup_failed.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-backup-failed"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  scopes              = [var.monitoring.log_analytics_workspace_id]
  description         = "A backup job for this storage account failed."
  severity            = try(var.monitoring.alerts.backup_failed.severity, 1)

  evaluation_frequency = "PT30M"
  window_duration      = "PT1H"

  criteria {
    query                   = <<-KQL
      AddonAzureBackupJobs
      | where BackupItemUniqueId has "${local.name}"
      | where JobStatus == "Failed"
      | summarize FailedJobs = count()
    KQL
    time_aggregation_method = "Total"
    metric_measure_column   = "FailedJobs"
    threshold               = 0
    operator                = "GreaterThan"

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [var.monitoring.action_group_id]
  }

  auto_mitigation_enabled = true
  skip_query_validation   = true
  tags                    = local.all_tags
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "backup_rpo" {
  count = var.backup.enabled && local.alerts_enabled && try(var.monitoring.alerts.backup_rpo.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-backup-rpo"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  scopes              = [var.monitoring.log_analytics_workspace_id]
  description         = "No successful backup completed for this storage account within the expected window (RPO breach)."
  severity            = try(var.monitoring.alerts.backup_rpo.severity, 1)

  evaluation_frequency = "PT1H"
  window_duration      = local.rpo_window_duration

  criteria {
    # summarize with no `by` always returns a row, so the rule still evaluates
    # when there are zero successful jobs — which is exactly the case to catch.
    query                   = <<-KQL
      AddonAzureBackupJobs
      | where BackupItemUniqueId has "${local.name}"
      | where JobStatus == "Completed"
      | summarize SuccessfulJobs = count()
    KQL
    time_aggregation_method = "Total"
    metric_measure_column   = "SuccessfulJobs"
    threshold               = 1
    operator                = "LessThan"

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [var.monitoring.action_group_id]
  }

  auto_mitigation_enabled = true
  skip_query_validation   = true
  tags                    = local.all_tags
}

# ------------------------------------------------------------------------------
# Optional management lock
# ------------------------------------------------------------------------------

resource "azurerm_management_lock" "this" {
  for_each = var.lock.enabled ? { this = var.lock } : {}

  name       = "lock-${local.name}"
  scope      = azurerm_storage_account.this.id
  lock_level = each.value.level
  notes      = "Managed by the storage module."
}
