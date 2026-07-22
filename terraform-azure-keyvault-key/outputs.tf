output "id" {
  description = "Versioned key ID (https://<vault>.vault.azure.net/keys/<name>/<version>). Use to pin a key."
  value       = azurerm_key_vault_key.this.id
}

output "key_id" {
  description = <<-EOT
    Versionless key ID (https://<vault>.vault.azure.net/keys/<name>). Recommended
    for the encryption interface: services that accept it auto-rotate to new key
    versions on their own. Feed this into a module's `encryption.key_id`.
  EOT
  value = azurerm_key_vault_key.this.versionless_id
}

output "name" {
  description = "Composed key name."
  value       = local.name
}

output "version" {
  description = "Current key version."
  value       = azurerm_key_vault_key.this.version
}

output "resource_id" {
  description = "Azure resource ID of the key (for RBAC scoping and Resource Graph)."
  value       = azurerm_key_vault_key.this.resource_id
}
