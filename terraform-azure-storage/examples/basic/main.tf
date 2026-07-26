# Smallest useful call: private blob + file endpoints, monitoring, backup on the
# module's own vault. Microsoft-managed keys, no zone redundancy.

module "storage" {
  source = "../../"

  application_code           = "myapp"
  environment                = "dev"
  location                   = "westeurope"
  target_resource_group_name = "rg-myapp-dev-001"

  company = "contoso"
  owner   = "platform-team"

  networking = {
    subnet_id = var.subnet_id
  }

  monitoring = {
    log_analytics_workspace_id = var.log_analytics_workspace_id
    action_group_id            = var.action_group_id
  }

  # backup defaults to enabled with 30-day retention at Gold.

  source_repo = "example"
}

output "private_endpoint_dns" {
  description = "Feed into your Private DNS registration."
  value       = module.storage.private_endpoint_dns
}
