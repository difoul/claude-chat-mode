output "id" {
  description = "Resource ID of the Key Vault. Used by the central layer and the keys module."
  value       = azurerm_key_vault.this.id
}

output "name" {
  description = "Composed Key Vault name."
  value       = local.name
}

output "vault_uri" {
  description = "Data-plane URI of the Key Vault (https://<name>.vault.azure.net/)."
  value       = azurerm_key_vault.this.vault_uri
}

output "tenant_id" {
  description = "Tenant ID the Key Vault is registered in."
  value       = azurerm_key_vault.this.tenant_id
}

output "private_endpoint_dns" {
  description = "FQDN + private IP pairs for external Private DNS registration, across all endpoints."
  value       = flatten([for pe in azurerm_private_endpoint.this : pe.custom_dns_configs])
}

output "diagnostic_setting_id" {
  description = "ID of the diagnostic setting, or null when monitoring is not configured."
  value       = one(azurerm_monitor_diagnostic_setting.this[*].id)
}
