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
  value       = azurerm_key_vault_key.this.versionless_id
}

output "name" {
  description = "Composed key name."
  value       = local.name
}

output "version" {
  description = "Current key version."
  value       = azurerm_key_vault_key.this.version
}

output "expiration_date" {
  description = <<-EOT
    Expiry of the current key version, as Azure reports it. This is the seed date
    the module set at creation until the first rotation, after which the rotation
    policy owns it.
  EOT
  value       = azurerm_key_vault_key.this.expiration_date
}

output "resource_id" {
  description = "Versioned Azure resource ID of the key (points at one key version)."
  value       = azurerm_key_vault_key.this.resource_id
}

output "key_resource_id" {
  description = <<-EOT
    Versionless Azure resource ID of the key
    (/subscriptions/.../providers/Microsoft.KeyVault/vaults/<vault>/keys/<key>).
    This is the ARM ID a role assignment scopes to — azurerm_role_assignment.scope
    cannot take the data-plane URI in key_id. Feed this into a module's
    encryption.key_resource_id so its self-grant is scoped to this key alone.
  EOT
  value       = azurerm_key_vault_key.this.resource_versionless_id
}
