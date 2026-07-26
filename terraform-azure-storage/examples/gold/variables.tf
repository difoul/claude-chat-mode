variable "subnet_id" {
  description = "Existing subnet for the private endpoints."
  type        = string
}

variable "cmk_key_id" {
  description = "Versionless data-plane URI of the CMK, from the keys module's key_id output."
  type        = string
}

variable "cmk_key_resource_id" {
  description = "ARM resource ID of the same CMK, from the keys module's key_resource_id output."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Existing Log Analytics workspace for diagnostics and alerts."
  type        = string
}

variable "action_group_id" {
  description = "Existing shared action group every alert notifies."
  type        = string
}

variable "central_backup_vault_id" {
  description = "Existing central Backup Vault. Its identity must already hold the backup role on the account."
  type        = string
}
