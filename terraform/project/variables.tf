variable "environment_prefix" {
  description = "Environment prefix"
  type        = string
}

variable "suffix" {
  description = "Random suffix for uniqueness"
  type        = string
}

variable "tags" {
  description = "Tags to apply to resources"
  type        = map(string)
}

variable "workload" {
  description = "Workload name"
  type        = string
}

variable "location" {
  description = "Azure region for resources"
  type        = string
}

variable "data_location" {
  description = "Azure region for data resources"
  type        = string
}

# ---------- API Management ----------
variable "publisher_name" {
  description = "Publisher name for the APIM instance"
  type        = string
}

variable "publisher_email" {
  description = "Publisher email for the APIM instance"
  type        = string
}

variable "apim_sku_name" {
  description = "APIM SKU. Must support MCP (Developer_1, BasicV2_1, StandardV2_1, Premium_1, PremiumV2_1)."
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
  description = "Route prefix for the MCP server (server URL becomes <gateway>/<path>/mcp)"
  type        = string
  default     = "databricks"
}

# ---------- Foundry MCP server (second OBO passthrough) ----------
variable "foundry_server_id" {
  description = "Resource name for the Foundry MCP server API (the actual APIM api-id you create out-of-band)"
  type        = string
  default     = "foundry-mcp"
}

variable "foundry_path" {
  description = "Route prefix for the Foundry MCP server (server URL becomes <gateway>/<path>/mcp)"
  type        = string
  default     = "foundry"
}

variable "foundry_resource" {
  description = "Entra resource URI of the Microsoft Foundry MCP server. Used as both the OBO scope (<resource>/.default) and the backend host. App A must hold the Foundry.Mcp.Tools delegated permission on this resource."
  type        = string
  default     = "https://mcp.ai.azure.com"
}

# ---------- Microsoft Learn MCP server (auth-at-APIM, no backend auth) ----------
variable "learn_server_id" {
  description = "Resource name (api-id) for the Microsoft Learn MCP server API (the actual APIM api-id you create out-of-band)"
  type        = string
  default     = "learn-mcp"
}

variable "learn_path" {
  description = "Route prefix for the Microsoft Learn MCP server (server URL becomes <gateway>/<path>/mcp)"
  type        = string
  default     = "learn"
}

variable "learn_mcp_url" {
  description = "Absolute URL of the public Microsoft Learn MCP endpoint. APIM requires an Entra token from the caller but forwards NO credential to this backend."
  type        = string
  default     = "https://learn.microsoft.com/api/mcp"
}

variable "databricks_mcp_url" {
  description = "Absolute URL of the Databricks managed MCP endpoint (e.g. https://adb-xxxx.azuredatabricks.net/api/2.0/mcp/genie)"
  type        = string
}

variable "mcp_transport_type" {
  description = "MCP transport type: streamable or sse"
  type        = string
  default     = "streamable"
}

# ---------- Microsoft Entra ID (On-Behalf-Of authentication) ----------
# The MCP server authenticates every caller with a Microsoft Entra ID access token and
# performs an On-Behalf-Of exchange to mint a per-user Databricks token. See the README
# "Per-user identity (OBO)" section for the two app registrations these values map to.
variable "entra_tenant_id" {
  description = "Microsoft Entra ID tenant ID (GUID)."
  type        = string
}

variable "mcp_api_app_id" {
  description = "Application (client) ID of the API app registration (the OBO middle-tier). Used as the inbound token audience (api://<id>) AND as the confidential client that performs the OBO exchange. This is the app that owns obo_client_secret and the Databricks user_impersonation permission."
  type        = string
}

variable "mcp_client_app_id" {
  description = "Application (client) ID of the public client app registration used by VS Code. The OAuth facade returns this as the DCR client, and (when set) the policy restricts inbound tokens to it via client-application-ids."
  type        = string
}

variable "obo_client_secret" {
  description = "Client secret of the API app registration (mcp_api_app_id), used by APIM to perform the OBO token exchange. Stored in Key Vault as a secret named value."
  type        = string
  sensitive   = true
}

variable "databricks_audience_app_id" {
  description = "Entra first-party application ID of the resource APIM requests an OBO token for. Defaults to the well-known Azure Databricks application ID; only change for sovereign clouds or non-Databricks backends."
  type        = string
  default     = "2ff814a6-3304-4ab8-85cb-cd0e6f879c1d"
}

variable "obo_cache_seconds" {
  description = "Seconds to cache each user's exchanged OBO token in the APIM internal cache. Keep below the Entra access-token lifetime (typically 60-90 min)."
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
