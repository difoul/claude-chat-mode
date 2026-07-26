variable "subnet_id" {
  description = "Existing subnet for the private endpoints."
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
