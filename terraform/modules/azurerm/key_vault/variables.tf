variable "name" {
  description = "Name of the Key Vault (3-24 chars, alphanumeric and hyphens)"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "apim_principal_id" {
  description = "Object ID of the API Management system-assigned managed identity"
  type        = string
}

variable "secret_name" {
  description = "Name of the secret that holds the backend (Databricks) token"
  type        = string
}

variable "secret_value" {
  description = "Value of the backend (Databricks) token"
  type        = string
  sensitive   = true
}

variable "secret_validity_days" {
  description = "Number of days from creation until the secret expires (must be within the policy-enforced maximum validity period)"
  type        = number
  default     = 90
}

variable "secret_content_type" {
  description = "Content type of the secret (required by the Key Vault guardrails policy)"
  type        = string
  default     = "text/plain"
}

variable "tags" {
  description = "Tags to apply to the resource"
  type        = map(string)
  default     = {}
}
