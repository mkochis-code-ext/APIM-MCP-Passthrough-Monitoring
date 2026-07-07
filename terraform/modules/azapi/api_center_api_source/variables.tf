variable "name" {
  description = "Name of the API source (integration) resource in API Center"
  type        = string
}

variable "api_center_id" {
  description = "Resource ID of the API Center service"
  type        = string
}

variable "api_management_id" {
  description = "Resource ID of the API Management instance to synchronize APIs (including MCP servers) from"
  type        = string
}

variable "import_specification" {
  description = "Whether to import API definitions (specs) along with metadata: always, never, or ondemand"
  type        = string
  default     = "never"

  validation {
    condition     = contains(["always", "never", "ondemand"], var.import_specification)
    error_message = "import_specification must be one of: always, never, ondemand."
  }
}

variable "target_lifecycle_stage" {
  description = "Lifecycle stage assigned to synchronized APIs in API Center"
  type        = string
  default     = "development"

  validation {
    condition     = contains(["design", "development", "testing", "preview", "production", "deprecated", "retired"], var.target_lifecycle_stage)
    error_message = "target_lifecycle_stage must be a valid API Center lifecycle stage."
  }
}
