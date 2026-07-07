variable "mcp_server_id" {
  description = "Resource name for the MCP server API"
  type        = string
  default     = "databricks-mcp"
}

variable "api_management_id" {
  description = "Resource ID of the API Management instance"
  type        = string
}

variable "display_name" {
  description = "Display name of the MCP server"
  type        = string
  default     = "Databricks MCP Server (via APIM)"
}

variable "description" {
  description = "Description of the MCP server"
  type        = string
  default     = "Passthrough MCP server fronting an Azure Databricks managed MCP endpoint."
}

variable "path" {
  description = "Route prefix for the MCP server (server URL becomes <gateway>/<path>/mcp)"
  type        = string
  default     = "databricks"
}

variable "backend_url" {
  description = "Absolute URL of the external (Databricks) MCP backend, e.g. https://adb-xxxx.azuredatabricks.net/api/2.0/mcp/genie"
  type        = string
}

variable "transport_type" {
  description = "MCP transport type: streamable or sse"
  type        = string
  default     = "streamable"
}

variable "subscription_required" {
  description = "Whether an APIM subscription key is required to call the MCP server"
  type        = bool
  default     = true
}

variable "policy_xml" {
  description = "Raw XML policy applied at the MCP server scope"
  type        = string
}
