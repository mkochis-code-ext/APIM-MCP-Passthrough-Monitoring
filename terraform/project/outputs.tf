output "resource_group_name" {
  description = "Name of the resource group"
  value       = module.resource_group.name
}

output "apim_name" {
  description = "Name of the API Management instance"
  value       = module.api_management.name
}

output "apim_gateway_url" {
  description = "Gateway URL of the API Management instance"
  value       = module.api_management.gateway_url
}

output "mcp_server_url" {
  description = "MCP server endpoint to configure in VS Code / GitHub Copilot"
  value       = "${module.api_management.gateway_url}/${var.mcp_path}/mcp"
}

output "mcp_server_id" {
  description = "Intended resource name for the MCP server API (used by the az rest setup script)"
  value       = var.mcp_server_id
}

output "mcp_server_policy_xml" {
  description = "Rendered server-scoped MCP policy. Apply to the MCP server after creating it (see README). Retrieve with: terraform output -raw mcp_server_policy_xml"
  value       = local.mcp_policy_xml
}

output "mcp_backend_host" {
  description = "Databricks host that APIM forwards MCP traffic to (backend base URL)"
  value       = local.databricks_host
}

output "mcp_backend_path" {
  description = "Databricks Genie path the MCP policy rewrites the outbound request to"
  value       = local.databricks_path
}

# ---------- Foundry MCP server ----------
output "foundry_server_url" {
  description = "Foundry MCP server endpoint to configure in VS Code (via APIM)"
  value       = "${local.gateway_url}/${var.foundry_path}/mcp"
}

output "foundry_server_id" {
  description = "Intended resource name for the Foundry MCP server API (used by the az rest setup script)"
  value       = var.foundry_server_id
}

output "foundry_server_policy_xml" {
  description = "Rendered OBO policy for the Foundry MCP server. Retrieve with: terraform output -raw foundry_server_policy_xml"
  value       = local.foundry_policy_xml
}

output "foundry_backend_host" {
  description = "Foundry MCP host that APIM forwards traffic to (backend base URL)"
  value       = local.foundry_backend_host
}

output "foundry_oauth_scope" {
  description = "OBO scope APIM requests for the Foundry resource"
  value       = local.foundry_oauth_scope
}

# ---------- Microsoft Learn MCP server (auth-at-APIM, no backend auth) ----------
output "learn_server_url" {
  description = "Microsoft Learn MCP server endpoint to configure in VS Code (via APIM)"
  value       = "${local.gateway_url}/${var.learn_path}/mcp"
}

output "learn_server_id" {
  description = "Intended resource name for the Learn MCP server API (used by the az rest setup script)"
  value       = var.learn_server_id
}

output "learn_server_policy_xml" {
  description = "Rendered auth-passthrough policy for the Learn MCP server (validates the caller then strips the token). Retrieve with: terraform output -raw learn_server_policy_xml"
  value       = local.learn_policy_xml
}

output "learn_backend_host" {
  description = "Microsoft Learn host that APIM forwards MCP traffic to (backend base URL)"
  value       = local.learn_backend_host
}

output "learn_backend_path" {
  description = "Microsoft Learn MCP path the policy rewrites the outbound request to"
  value       = local.learn_backend_path
}

output "mcp_named_value_name" {
  description = "Name of the Key Vault-backed APIM named value holding the OBO client secret. This is the value to refreshSecret after rotating the secret."
  value       = local.obo_secret_named_value
}

output "prm_metadata_json" {
  description = "Protected Resource Metadata (RFC 9728) document to serve at <gateway>/.well-known/oauth-protected-resource for MCP OAuth discovery. Retrieve with: terraform output -raw prm_metadata_json"
  value       = local.prm_metadata_json
}

output "prm_well_known_url" {
  description = "URL where the Protected Resource Metadata document must be served"
  value       = "${local.gateway_url}/.well-known/oauth-protected-resource"
}

output "oauth_scope" {
  description = "Delegated scope the MCP client requests and the OAuth facade forwards to Entra"
  value       = local.oauth_scope
}

output "entra_tenant_id" {
  description = "Entra tenant ID used by the OAuth facade"
  value       = var.entra_tenant_id
}

output "mcp_client_app_id" {
  description = "VS Code public client app registration ID returned by the facade DCR shim"
  value       = var.mcp_client_app_id
}

output "application_insights_name" {
  description = "Name of the Application Insights instance"
  value       = module.application_insights.name
}

output "mcp_dashboard_id" {
  description = "Resource ID of the MCP observability Azure Monitor Workbook. Open it in the Azure portal under Monitor > Workbooks (or the App Insights resource)."
  value       = module.mcp_dashboard.id
}

output "api_center_name" {
  description = "Name of the API Center service"
  value       = module.api_center.name
}

output "key_vault_name" {
  description = "Name of the Key Vault holding the backend token"
  value       = module.key_vault.name
}

output "databricks_workspace_url" {
  description = "Databricks workspace URL (only when created by this deployment)"
  value       = var.create_databricks_workspace ? module.databricks_workspace[0].workspace_url : null
}
