variable "name" {
  description = "Resource name of the named value"
  type        = string
}

variable "display_name" {
  description = "Display name referenced in policies as {{display_name}}"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group name"
  type        = string
}

variable "api_management_name" {
  description = "Name of the API Management instance"
  type        = string
}

variable "key_vault_secret_id" {
  description = "Versionless Key Vault secret ID that holds the backend token"
  type        = string
}
