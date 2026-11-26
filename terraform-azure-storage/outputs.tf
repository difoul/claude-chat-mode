output "id" {
  description = "Resource ID of the storage account. Used by the central assignment layer."
  value       = azurerm_storage_account.this.id
}

output "name" {
  description = "Composed storage account name."
  value       = azurerm_storage_account.this.name
}

output "primary_blob_endpoint" {
  description = "Blob service endpoint (https://<name>.blob.core.windows.net/)."
  value       = azurerm_storage_account.this.primary_blob_endpoint
}

output "primary_file_endpoint" {
  description = "File service endpoint (https://<name>.file.core.windows.net/)."
  value       = azurerm_storage_account.this.primary_file_endpoint
}

output "primary_dfs_endpoint" {
  description = "Data Lake (dfs) service endpoint."
  value       = azurerm_storage_account.this.primary_dfs_endpoint
}

output "identity_principal_id" {
  description = "Principal ID of the module's user-assigned identity. Null unless CMK encryption is enabled."
  value       = one(azurerm_user_assigned_identity.cmk[*].principal_id)
}

output "identity_id" {
  description = "Resource ID of the module's user-assigned identity. Null unless CMK encryption is enabled."
  value       = one(azurerm_user_assigned_identity.cmk[*].id)
}

output "backup_vault_id" {
  description = "Backup Vault protecting this account — the module's own vault, or the central vault that was passed in. Null when backup is disabled."
  value       = local.backup_vault_id
}

output "backup_vault_principal_id" {
  description = "Principal ID of the module-created Backup Vault's identity. Null when backup is disabled or a central vault was passed in."
  value       = one(azurerm_data_protection_backup_vault.this[*].identity[0].principal_id)
}

output "private_endpoint_dns" {
  description = "FQDN + private IP pairs for external Private DNS registration, across all endpoints."
  value       = flatten([for pe in azurerm_private_endpoint.this : pe.custom_dns_configs])
}
