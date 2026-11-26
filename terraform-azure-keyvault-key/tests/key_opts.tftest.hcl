# Plan-only checks on a mocked provider: no Azure credentials needed.

mock_provider "azurerm" {}

variables {
  application_code = "myapp"
  environment      = "dev"
  company          = "contoso"
  owner            = "platform-team"
  source_repo      = "test"
  key_vault_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.KeyVault/vaults/kv-myapp-dev-001"
}

run "rsa_defaults_to_all_operations" {
  command = plan

  assert {
    condition     = toset(azurerm_key_vault_key.this.key_opts) == toset(["decrypt", "encrypt", "sign", "unwrapKey", "verify", "wrapKey"])
    error_message = "An RSA key must default to all six operations."
  }
}

run "ec_defaults_to_sign_and_verify" {
  command = plan

  variables {
    key_type = "EC"
  }

  assert {
    condition     = toset(azurerm_key_vault_key.this.key_opts) == toset(["sign", "verify"])
    error_message = "An EC key must default to sign and verify only."
  }
}

run "explicit_list_is_kept" {
  command = plan

  variables {
    key_opts = ["unwrapKey", "wrapKey"]
  }

  assert {
    condition     = toset(azurerm_key_vault_key.this.key_opts) == toset(["unwrapKey", "wrapKey"])
    error_message = "An explicit key_opts list must be used as given."
  }
}

run "rejects_unknown_operation" {
  command = plan

  variables {
    key_opts = ["purge"]
  }

  expect_failures = [var.key_opts]
}
