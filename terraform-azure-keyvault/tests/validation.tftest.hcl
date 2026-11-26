# Variable validation runs before Terraform configures the provider, so these
# tests need no Azure credentials. One run block per validation rule the module
# declares — those rules are its contract with callers.
#
# mock_provider stands in for azurerm so the suite runs anywhere, including CI
# with no Azure credentials.

mock_provider "azurerm" {
  # azurerm_key_vault validates tenant_id as a UUID, so the mocked data source
  # must return one.
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
      object_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  application_code           = "myapp"
  environment                = "dev"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-dev-001"
  company                    = "contoso"
  owner                      = "platform-team"
  source_repo                = "test"

  networking = {
    subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
  }
}

# ------------------------------------------------------------------------------
# Base variables
# ------------------------------------------------------------------------------

run "rejects_unknown_environment" {
  command = plan
  variables {
    environment = "prod" # the valid value is prd
  }
  expect_failures = [var.environment]
}

run "rejects_long_application_code" {
  command = plan
  variables {
    application_code = "abcdefghijklmn" # 14 chars: the name would exceed 24
  }
  expect_failures = [var.application_code]
}

run "rejects_bad_object_index" {
  command = plan
  variables {
    object_index = "12"
  }
  expect_failures = [var.object_index]
}

# ------------------------------------------------------------------------------
# Service variables
# ------------------------------------------------------------------------------

run "rejects_unknown_sku" {
  command = plan
  variables {
    sku_name = "basic"
  }
  expect_failures = [var.sku_name]
}

run "rejects_soft_delete_out_of_range" {
  command = plan
  variables {
    soft_delete_retention_days = 6
  }
  expect_failures = [var.soft_delete_retention_days]
}

# ------------------------------------------------------------------------------
# networking
# ------------------------------------------------------------------------------

run "rejects_unknown_subresource" {
  command = plan
  variables {
    networking = {
      subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_endpoints = { blob = {} }
    }
  }
  expect_failures = [var.networking]
}

run "rejects_integration_subnet" {
  command = plan
  variables {
    networking = {
      subnet_id             = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      integration_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/int"
    }
  }
  expect_failures = [var.networking]
}

run "rejects_bad_private_ip" {
  command = plan
  variables {
    networking = {
      subnet_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_endpoints = { vault = { private_ip_address = "10.0.1.300" } }
    }
  }
  expect_failures = [var.networking]
}

# ------------------------------------------------------------------------------
# lock
# ------------------------------------------------------------------------------

run "rejects_unknown_lock_level" {
  command = plan
  variables {
    lock = { enabled = true, level = "NoDelete" }
  }
  expect_failures = [var.lock]
}

# ------------------------------------------------------------------------------
# monitoring
# ------------------------------------------------------------------------------

run "rejects_alerts_without_action_group" {
  command = plan
  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
    }
  }
  expect_failures = [var.monitoring]
}

run "rejects_unknown_log_category" {
  command = plan
  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
      action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
      log_categories             = ["StorageRead"]
    }
  }
  expect_failures = [var.monitoring]
}

run "rejects_bad_severity" {
  command = plan
  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
      action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
      alerts                     = { deletion = { severity = 5 } }
    }
  }
  expect_failures = [var.monitoring]
}

run "rejects_saturation_over_100" {
  command = plan
  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
      action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
      alerts                     = { saturation = { threshold = 150 } }
    }
  }
  expect_failures = [var.monitoring]
}

# ------------------------------------------------------------------------------
# Full plans
# ------------------------------------------------------------------------------

run "plans_without_monitoring" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 0
    error_message = "No diagnostic setting expected when monitoring is null."
  }
  assert {
    condition     = length(azurerm_monitor_scheduled_query_rules_alert_v2.deletion) == 0
    error_message = "No alerts expected when monitoring is null."
  }
}

run "plans_gold_monitoring" {
  command = plan

  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
      action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
      log_categories             = ["AzurePolicyEvaluationDetails"]
    }
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 1
    error_message = "Diagnostic setting expected when monitoring is set."
  }
  assert {
    condition     = toset(local.log_categories) == toset(["AuditEvent", "AzurePolicyEvaluationDetails"])
    error_message = "AuditEvent must always be collected, alongside the requested categories."
  }
  assert {
    condition = (
      length(azurerm_monitor_metric_alert.availability) == 1 &&
      length(azurerm_monitor_metric_alert.latency) == 1 &&
      length(azurerm_monitor_metric_alert.saturation) == 1 &&
      length(azurerm_monitor_scheduled_query_rules_alert_v2.deletion) == 1
    )
    error_message = "All four alerts are on by default."
  }
}

run "plans_diagnostics_without_alerts" {
  command = plan

  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
      alerts                     = { enabled = false }
    }
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 1 && length(azurerm_monitor_metric_alert.availability) == 0
    error_message = "Diagnostics without alerts must not require an action group."
  }
}
