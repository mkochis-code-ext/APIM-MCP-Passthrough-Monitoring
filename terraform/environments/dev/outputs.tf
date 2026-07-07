output "resource_group_name" {
  description = "Name of the resource group"
  value       = module.project.resource_group_name
}

output "apim_name" {
  description = "Name of the API Management instance"
  value       = module.project.apim_name
}

output "apim_gateway_url" {
  description = "Gateway URL of the API Management instance"
  value       = module.project.apim_gateway_url
}

output "mcp_server_url" {
  description = "MCP server endpoint to configure in VS Code / GitHub Copilot"
  value       = module.project.mcp_server_url
}

output "mcp_server_id" {
  description = "Intended resource name for the MCP server API (used by the az rest setup script)"
  value       = module.project.mcp_server_id
}

output "mcp_server_policy_xml" {
  description = "Rendered server-scoped MCP policy. Retrieve with: terraform output -raw mcp_server_policy_xml"
  value       = module.project.mcp_server_policy_xml
}

output "mcp_backend_host" {
  description = "Databricks host that APIM forwards MCP traffic to"
  value       = module.project.mcp_backend_host
}

output "mcp_backend_path" {
  description = "Databricks Genie path the MCP policy rewrites the outbound request to"
  value       = module.project.mcp_backend_path
}

# ---------- Foundry MCP server ----------
output "foundry_server_url" {
  description = "Foundry MCP server endpoint to configure in VS Code (via APIM)"
  value       = module.project.foundry_server_url
}

output "foundry_server_id" {
  description = "Intended api-id for the Foundry MCP server (used by the az rest setup script)"
  value       = module.project.foundry_server_id
}

output "foundry_server_policy_xml" {
  description = "Rendered OBO policy for the Foundry MCP server. Retrieve with: terraform output -raw foundry_server_policy_xml"
  value       = module.project.foundry_server_policy_xml
}

output "foundry_backend_host" {
  description = "Foundry MCP host that APIM forwards traffic to"
  value       = module.project.foundry_backend_host
}

output "foundry_oauth_scope" {
  description = "OBO scope APIM requests for the Foundry resource"
  value       = module.project.foundry_oauth_scope
}

# ---------- Microsoft Learn MCP server (auth-at-APIM, no backend auth) ----------
output "learn_server_url" {
  description = "Microsoft Learn MCP server endpoint to configure in VS Code (via APIM)"
  value       = module.project.learn_server_url
}

output "learn_server_id" {
  description = "Intended api-id for the Learn MCP server (used by the az rest setup script)"
  value       = module.project.learn_server_id
}

output "learn_server_policy_xml" {
  description = "Rendered auth-passthrough policy for the Learn MCP server. Retrieve with: terraform output -raw learn_server_policy_xml"
  value       = module.project.learn_server_policy_xml
}

output "learn_backend_host" {
  description = "Microsoft Learn host that APIM forwards MCP traffic to"
  value       = module.project.learn_backend_host
}

output "learn_backend_path" {
  description = "Microsoft Learn MCP path the policy rewrites the outbound request to"
  value       = module.project.learn_backend_path
}

output "mcp_named_value_name" {
  description = "Name of the Key Vault-backed APIM named value holding the OBO client secret (refreshSecret after rotating it)"
  value       = module.project.mcp_named_value_name
}

output "prm_metadata_json" {
  description = "Protected Resource Metadata (RFC 9728) document for MCP OAuth discovery. Retrieve with: terraform output -raw prm_metadata_json"
  value       = module.project.prm_metadata_json
}

output "prm_well_known_url" {
  description = "URL where the Protected Resource Metadata document must be served (obo mode)"
  value       = module.project.prm_well_known_url
}

output "oauth_scope" {
  description = "Delegated scope the MCP client requests and the OAuth facade forwards to Entra (obo mode)"
  value       = module.project.oauth_scope
}

output "entra_tenant_id" {
  description = "Entra tenant ID used by the OAuth facade (obo mode)"
  value       = module.project.entra_tenant_id
}

output "mcp_client_app_id" {
  description = "VS Code public client app registration ID returned by the facade DCR shim (obo mode)"
  value       = module.project.mcp_client_app_id
}

output "application_insights_name" {
  description = "Name of the Application Insights instance"
  value       = module.project.application_insights_name
}

output "api_center_name" {
  description = "Name of the API Center service"
  value       = module.project.api_center_name
}

output "key_vault_name" {
  description = "Name of the Key Vault holding the backend token"
  value       = module.project.key_vault_name
}

output "databricks_workspace_url" {
  description = "Databricks workspace URL (only when created by this deployment)"
  value       = module.project.databricks_workspace_url
}
