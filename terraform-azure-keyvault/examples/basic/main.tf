# Smallest useful call: private endpoint only, no diagnostics, no alerts.
# This is the Bronze shape and still works unchanged on 0.2.0.

module "keyvault" {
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

  source_repo = "example"
}

output "private_endpoint_dns" {
  description = "Feed into your Private DNS registration."
  value       = module.keyvault.private_endpoint_dns
}
