# Variable validation runs before Terraform configures the provider, so these
# tests need no Azure credentials. One run block per validation rule the module
# declares — those rules are its contract with callers.
#
# The module declares no provider (a module never should), but `terraform test`
# configures one before it evaluates anything — and a real azurerm provider would
# try to authenticate. mock_provider stands in for it so the suite runs anywhere,
# including CI with no Azure credentials.

mock_provider "azurerm" {}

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

  monitoring = {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
    action_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Insights/actionGroups/ag"
  }
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "prod" # the valid value is prd
  }

  expect_failures = [var.environment]
}

run "rejects_uppercase_application_code" {
  command = plan

  variables {
    application_code = "MyApp"
  }

  expect_failures = [var.application_code]
}

run "rejects_non_three_digit_object_index" {
  command = plan

  variables {
    object_index = "12"
  }

  expect_failures = [var.object_index]
}

run "rejects_unsupported_private_endpoint_subresource" {
  command = plan

  variables {
    networking = {
      subnet_id         = "/subscriptions/s/rg/snet"
      private_endpoints = { vault = {} } # that is Key Vault's sub-resource
    }
  }

  expect_failures = [var.networking]
}

run "rejects_dfs_endpoint_without_blob" {
  command = plan

  variables {
    networking = {
      subnet_id         = "/subscriptions/s/rg/snet"
      private_endpoints = { dfs = {} }
    }
  }

  expect_failures = [var.networking]
}

run "rejects_integration_subnet_on_pe_only_service" {
  command = plan

  variables {
    networking = {
      subnet_id             = "/subscriptions/s/rg/snet"
      integration_subnet_id = "/subscriptions/s/rg/snet-integration"
    }
  }

  expect_failures = [var.networking]
}

run "rejects_invalid_static_private_ip" {
  command = plan

  variables {
    networking = {
      subnet_id         = "/subscriptions/s/rg/snet"
      private_endpoints = { blob = { private_ip_address = "10.0.0.300" } }
    }
  }

  expect_failures = [var.networking]
}

run "requires_key_id_when_encryption_enabled" {
  command = plan

  variables {
    encryption = { enabled = true }
  }

  expect_failures = [var.encryption]
}

run "rejects_key_resource_id_given_as_data_plane_uri" {
  command = plan

  variables {
    encryption = {
      enabled         = true
      key_id          = "https://kv-myapp-dev-001.vault.azure.net/keys/cmk"
      key_resource_id = "https://kv-myapp-dev-001.vault.azure.net/keys/cmk"
    }
  }

  expect_failures = [var.encryption]
}

run "rejects_explicit_zones" {
  command = plan

  variables {
    high_availability = {
      enabled = true
      zones   = ["1", "2"]
    }
  }

  expect_failures = [var.high_availability]
}

run "rejects_backup_retention_above_operational_maximum" {
  command = plan

  variables {
    backup = {
      enabled        = true
      retention_days = 400 # operational backup caps at 360
    }
  }

  expect_failures = [var.backup]
}

run "rejects_backup_retention_below_company_minimum" {
  command = plan

  variables {
    backup = {
      enabled        = true
      retention_days = 3
    }
  }

  expect_failures = [var.backup]
}

run "requires_action_group_when_alerts_enabled" {
  command = plan

  variables {
    monitoring = {
      log_analytics_workspace_id = "/subscriptions/s/rg/law"
      alerts                     = { enabled = true }
    }
  }

  expect_failures = [var.monitoring]
}

run "rejects_invalid_lock_level" {
  command = plan

  variables {
    lock = {
      enabled = true
      level   = "ReadWrite"
    }
  }

  expect_failures = [var.lock]
}

# ------------------------------------------------------------------------------
# Preconditions and whole-module planning
# ------------------------------------------------------------------------------

run "rejects_name_overflow_when_random_suffix_is_added" {
  command = plan

  variables {
    application_code   = "sixteencharacter" # 16 chars: exactly fills the budget
    random_name_suffix = true               # ...and the suffix pushes it to 28
  }

  expect_failures = [azurerm_storage_account.this]
}

run "rejects_point_in_time_restore_shorter_than_one_day" {
  command = plan

  variables {
    blob_soft_delete_days = 1 # restore window would be 0 days
    backup                = { enabled = true }
  }

  expect_failures = [azurerm_storage_account.this]
}

run "plans_clean_with_defaults" {
  command = plan
}

run "plans_clean_with_cmk_and_every_endpoint" {
  command = plan

  variables {
    encryption = {
      enabled         = true
      key_id          = "https://kv-myapp-dev-001.vault.azure.net/keys/cmk"
      key_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-myapp-dev-001/keys/cmk"
    }

    high_availability = { enabled = true }

    networking = {
      subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet"
      private_endpoints = {
        blob  = { private_ip_address = "10.0.1.10" }
        file  = {}
        queue = {}
        table = {}
        web   = {}
        dfs   = {}
      }
    }

    backup = {
      enabled        = true
      retention_days = 90
      geo_redundant  = true
    }

    lock = { enabled = true }
  }
}
