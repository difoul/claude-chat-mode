# Gold: premium (HSM-backed) vault, static private IP, delete lock, diagnostics
# and all four alerts — availability, latency, saturation and deletion.

module "keyvault" {
  source = "../../"

  application_code           = "myapp"
  environment                = "prd"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-prd-001"

  company = "contoso"
  owner   = "platform-team"

  sku_name                   = "premium"
  soft_delete_retention_days = 90

  networking = {
    subnet_id         = var.subnet_id
    private_endpoints = { vault = { private_ip_address = "10.0.1.10" } }
  }

  monitoring = {
    log_analytics_workspace_id = var.log_analytics_workspace_id
    action_group_id            = var.action_group_id

    alerts = {
      # Example override: page earlier on saturation for a busy CMK vault.
      saturation = { threshold = 60 }
    }
  }

  lock = {
    enabled = true
    level   = "CanNotDelete"
  }

  source_repo = "example"
}

output "id" {
  description = "Feed into the keys module's key_vault_id."
  value       = module.keyvault.id
}

output "private_endpoint_dns" {
  description = "Feed into your Private DNS registration."
  value       = module.keyvault.private_endpoint_dns
}
