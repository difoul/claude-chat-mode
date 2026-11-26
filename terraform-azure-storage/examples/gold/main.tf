# Full Gold posture: zone-redundant, customer-managed key, geo-redundant backup
# on a central Backup Vault, all five sub-resources exposed privately.

# The CMK comes from the keys module, deployed earlier:
#
#   module "cmk" {
#     source           = "git::https://<host>/terraform-azure-keyvault-key.git?ref=v0.1.0"
#     application_code = "myapp"
#     environment      = "prd"
#     key_vault_id     = module.keyvault.id
#     key_type         = "RSA-HSM"
#     ...
#   }
#
# then key_id = module.cmk.key_id and key_resource_id = module.cmk.key_resource_id.
# Passed in as variables here so the example stands alone and can be validated.

module "storage" {
  source = "../../"

  application_code           = "myapp"
  environment                = "prd"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-prd-001"

  company = "contoso"
  owner   = "platform-team"

  networking = {
    subnet_id = var.subnet_id
    private_endpoints = {
      blob = {}
      file = {}
      dfs  = {} # requires blob, which is present above
    }
  }

  encryption = {
    enabled         = true
    key_id          = var.cmk_key_id          # data-plane URI, used by the account
    key_resource_id = var.cmk_key_resource_id # ARM ID, used by the self-grant
  }

  # Decide this before the first apply — LRS <-> ZRS replaces the account.
  high_availability = {
    enabled = true
  }

  monitoring = {
    log_analytics_workspace_id = var.log_analytics_workspace_id
    action_group_id            = var.action_group_id

    alerts = {
      availability = { threshold = 99.9, severity = 0 }
      latency      = { threshold = 500 }
      backup_rpo   = { window_hours = 6 }
    }
  }

  backup = {
    enabled        = true
    retention_days = 90
    geo_redundant  = true
    vault_id       = var.central_backup_vault_id # central layer grants its identity
  }

  lock = {
    enabled = true
    level   = "CanNotDelete"
  }

  source_repo = "example"
}
