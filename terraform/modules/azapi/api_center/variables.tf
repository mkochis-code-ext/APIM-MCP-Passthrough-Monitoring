variable "name" {
  description = "Name of the API Center service"
  type        = string
}

variable "resource_group_id" {
  description = "Resource ID of the parent resource group"
  type        = string
}

variable "location" {
  description = "Azure region"
  type        = string
}

variable "tags" {
  description = "Tags to apply to the resource"
  type        = map(string)
  default     = {}
}
