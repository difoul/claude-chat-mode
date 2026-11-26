data "azurerm_client_config" "current" {}

# ------------------------------------------------------------------------------
# Naming, tagging and derived locals
# ------------------------------------------------------------------------------

resource "random_integer" "index" {
  count = var.object_index == "000" ? 1 : 0
  min   = 1
  max   = 999
}

locals {
  type        = "kv"       # baked per module
  module_name = "keyvault" # baked per module

  object_index = var.object_index == "000" ? format("%03d", random_integer.index[0].result) : var.object_index

  name_raw = "${local.type}-${var.application_code}-${var.environment}-${local.object_index}"

  # Key Vault allows hyphens and fits the standard hyphenated pattern.
  name = local.name_raw

  # Key Vault exposes a single "vault" sub-resource for private endpoints.
  default_subresources = ["vault"]
  pe_targets = length(var.networking.private_endpoints) > 0 ? var.networking.private_endpoints : {
    for s in local.default_subresources : s => { private_ip_address = null }
  }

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

  # Monitoring is optional: null means no diagnostic setting and no alerts.
  monitoring_enabled = var.monitoring != null
  alerts_enabled     = local.monitoring_enabled && try(var.monitoring.alerts.enabled, true)

  # AuditEvent is always collected — the deletion alert queries it.
  log_categories = local.monitoring_enabled ? distinct(concat(["AuditEvent"], var.monitoring.log_categories)) : []

  # AuditEvent operations that remove data from the vault.
  deletion_operations = [
    "VaultDelete",
    "KeyDelete", "KeyPurge",
    "SecretDelete", "SecretPurge",
    "CertificateDelete", "CertificatePurge",
  ]
}

# ------------------------------------------------------------------------------
# Key Vault (control plane only — no keys, no identity, no role assignments)
# ------------------------------------------------------------------------------

resource "azurerm_key_vault" "this" {
  name                = local.name
  location            = var.location
  resource_group_name = var.target_resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = var.sku_name

  # RBAC data-plane authorization: access is granted by the central layer.
  rbac_authorization_enabled = true

  # Forbidden configurations, enforced here.
  purge_protection_enabled      = true
  soft_delete_retention_days    = var.soft_delete_retention_days
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = local.all_tags

  lifecycle {
    precondition {
      condition     = length(local.name) <= 24
      error_message = "Composed Key Vault name '${local.name}' exceeds 24 characters; shorten application_code."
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
    private_connection_resource_id = azurerm_key_vault.this.id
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
# Diagnostic settings (Silver) — only when monitoring is configured
# ------------------------------------------------------------------------------

resource "azurerm_monitor_diagnostic_setting" "this" {
  count = local.monitoring_enabled ? 1 : 0

  name                       = "diag-${local.name}"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.monitoring.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = toset(local.log_categories)
    content {
      category = enabled_log.value
    }
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

# ------------------------------------------------------------------------------
# Baseline alerts (Silver)
# ------------------------------------------------------------------------------

resource "azurerm_monitor_metric_alert" "availability" {
  count = local.alerts_enabled && try(var.monitoring.alerts.availability.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-availability"
  resource_group_name = var.target_resource_group_name
  scopes              = [azurerm_key_vault.this.id]
  description         = "Key Vault availability dropped below the agreed threshold."
  severity            = try(var.monitoring.alerts.availability.severity, 1)
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.KeyVault/vaults"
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
  scopes              = [azurerm_key_vault.this.id]
  description         = "Key Vault API latency exceeded the agreed threshold."
  severity            = try(var.monitoring.alerts.latency.severity, 2)
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.KeyVault/vaults"
    metric_name      = "ServiceApiLatency"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = try(var.monitoring.alerts.latency.threshold, 1000)
  }

  action {
    action_group_id = var.monitoring.action_group_id
  }

  tags = local.all_tags
}

# Saturation is the share of the vault's request quota in use. Near 100 % the
# vault throttles (HTTP 429), which breaks every service that unwraps a CMK here.
resource "azurerm_monitor_metric_alert" "saturation" {
  count = local.alerts_enabled && try(var.monitoring.alerts.saturation.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-saturation"
  resource_group_name = var.target_resource_group_name
  scopes              = [azurerm_key_vault.this.id]
  description         = "Key Vault capacity used exceeded the agreed threshold; throttling is close."
  severity            = try(var.monitoring.alerts.saturation.severity, 2)
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.KeyVault/vaults"
    metric_name      = "SaturationShoebox"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = try(var.monitoring.alerts.saturation.threshold, 75)
  }

  action {
    action_group_id = var.monitoring.action_group_id
  }

  tags = local.all_tags
}

# ------------------------------------------------------------------------------
# Data-protection alert (Gold)
#
# Key Vault has no backup job, so the Gold backup-health alerts do not apply.
# What Gold protects against here is losing a key, secret or certificate — so the
# module alerts on every delete or purge. A deleted object stays recoverable for
# soft_delete_retention_days; this alert is what makes sure someone notices in
# time.
# ------------------------------------------------------------------------------

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "deletion" {
  count = local.alerts_enabled && try(var.monitoring.alerts.deletion.enabled, true) ? 1 : 0

  name                = "alrt-${local.name}-deletion"
  location            = var.location
  resource_group_name = var.target_resource_group_name
  scopes              = [var.monitoring.log_analytics_workspace_id]
  description         = "A key, secret, certificate or the vault itself was deleted or purged. Recover it within the soft-delete window if this was not intended."
  severity            = try(var.monitoring.alerts.deletion.severity, 1)

  evaluation_frequency = "PT15M"
  window_duration      = "PT15M"

  criteria {
    query                   = <<-KQL
      AzureDiagnostics
      | where ResourceProvider == "MICROSOFT.KEYVAULT"
      | where _ResourceId =~ "${azurerm_key_vault.this.id}"
      | where OperationName in~ (${join(", ", [for o in local.deletion_operations : "\"${o}\""])})
      | summarize Deletions = count()
    KQL
    time_aggregation_method = "Total"
    metric_measure_column   = "Deletions"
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
  # AzureDiagnostics does not exist in a new workspace until the first log lands;
  # without this the first apply fails on a table that cannot exist yet.
  skip_query_validation = true
  tags                  = local.all_tags

  depends_on = [azurerm_monitor_diagnostic_setting.this]
}

# ------------------------------------------------------------------------------
# Optional management lock
# ------------------------------------------------------------------------------

resource "azurerm_management_lock" "this" {
  for_each = var.lock.enabled ? { this = var.lock } : {}

  name       = "lock-${local.name}"
  scope      = azurerm_key_vault.this.id
  lock_level = each.value.level
  notes      = "Managed by the keyvault module."
}
