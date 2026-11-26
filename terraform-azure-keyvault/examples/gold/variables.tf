variable "subnet_id" {
  description = "Subnet for the Key Vault private endpoint."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives Key Vault logs and metrics."
  type        = string
}

variable "action_group_id" {
  description = "Shared action group every alert notifies."
  type        = string
}
