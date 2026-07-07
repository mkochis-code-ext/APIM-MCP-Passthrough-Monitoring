output "id" {
  description = "ID of the MCP server API resource"
  value       = azapi_resource.mcp_server.id
}

output "name" {
  description = "Resource name of the MCP server"
  value       = azapi_resource.mcp_server.name
}

output "path" {
  description = "Route prefix of the MCP server"
  value       = var.path
}
