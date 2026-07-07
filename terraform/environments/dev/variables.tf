variable "subscription_id" {
  description = "Azure subscription ID to deploy resources into (MCAPS external subscription)"
  type        = string
}

variable "environment_prefix" {
  description = "Environment prefix (e.g., dev, prod)"
  type        = string
  default     = "dev"
}

variable "workload" {
  description = "Workload name"
  type        = string
  default     = "apimobs"
}

variable "location" {
  description = "Azure region for resources"
  type        = string
  default     = "eastus2"
}

variable "data_location" {
  description = "Azure region for data resources (defaults to location if not specified)"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Tags to apply to all resources"
  type        = map(string)
  default = {
    Project = "APIM MCP Observability Demo"
    Owner   = "Mason Kochis"
  }
}

# ---------- API Management ----------
variable "publisher_name" {
  description = "Publisher name for the APIM instance"
  type        = string
  default     = "MCP Observability Demo"
}

variable "publisher_email" {
  description = "Publisher email for the APIM instance"
  type        = string
}

variable "apim_sku_name" {
  description = "APIM SKU. Developer_1 is cheapest MCP-capable; BasicV2_1 provisions faster."
  type        = string
  default     = "Developer_1"
}

# ---------- MCP server ----------
variable "mcp_server_id" {
  description = "Resource name for the MCP server API"
  type        = string
  default     = "databricks-mcp"
}

variable "mcp_path" {
  description = "Route prefix for the MCP server"
  type        = string
  default     = "databricks"
}

# ---------- Foundry MCP server (second OBO passthrough) ----------
variable "foundry_server_id" {
  description = "Resource name (api-id) for the Foundry MCP server API"
  type        = string
  default     = "foundry-mcp"
}

variable "foundry_path" {
  description = "Route prefix for the Foundry MCP server"
  type        = string
  default     = "foundry"
}

variable "foundry_resource" {
  description = "Entra resource URI of the Microsoft Foundry MCP server (OBO scope + backend host)."
  type        = string
  default     = "https://mcp.ai.azure.com"
}

# ---------- Microsoft Learn MCP server (auth-at-APIM, no backend auth) ----------
variable "learn_server_id" {
  description = "Resource name (api-id) for the Microsoft Learn MCP server API"
  type        = string
  default     = "learn-mcp"
}

variable "learn_path" {
  description = "Route prefix for the Microsoft Learn MCP server"
  type        = string
  default     = "learn"
}

variable "learn_mcp_url" {
  description = "Absolute URL of the public Microsoft Learn MCP endpoint. APIM requires a caller Entra token but forwards no credential to this backend."
  type        = string
  default     = "https://learn.microsoft.com/api/mcp"
}

variable "databricks_mcp_url" {
  description = "Absolute URL of the Databricks managed MCP endpoint"
  type        = string
}

variable "mcp_transport_type" {
  description = "MCP transport type: streamable or sse"
  type        = string
  default     = "streamable"
}

# ---------- Microsoft Entra ID (On-Behalf-Of authentication) ----------
variable "entra_tenant_id" {
  description = "Microsoft Entra ID tenant ID (GUID)."
  type        = string
}

variable "mcp_api_app_id" {
  description = "App (client) ID of the API app registration (OBO middle-tier): token audience api://<id>, owns obo_client_secret and the Databricks user_impersonation permission."
  type        = string
}

variable "mcp_client_app_id" {
  description = "App (client) ID of the VS Code public client app registration (loopback redirects). Returned by the OAuth facade DCR shim; also locks inbound tokens to this client."
  type        = string
}

variable "obo_client_secret" {
  description = "Client secret of the API app registration (mcp_api_app_id), used for the OBO exchange (stored in Key Vault)."
  type        = string
  sensitive   = true
}

variable "databricks_audience_app_id" {
  description = "Entra resource app ID to request the OBO token for. Defaults to the well-known Azure Databricks application ID."
  type        = string
  default     = "2ff814a6-3304-4ab8-85cb-cd0e6f879c1d"
}

variable "obo_cache_seconds" {
  description = "Seconds to cache each user's exchanged OBO token (keep below the Entra token lifetime)."
  type        = number
  default     = 3000
}

# ---------- Policy tuning ----------
variable "rate_limit_calls" {
  description = "Rate-limit call count for the demo throttle policy"
  type        = number
  default     = 5
}

variable "rate_limit_period" {
  description = "Rate-limit renewal period in seconds"
  type        = number
  default     = 30
}

# ---------- Optional ----------
variable "create_databricks_workspace" {
  description = "Create an Azure Databricks workspace as part of this deployment"
  type        = bool
  default     = false
}
