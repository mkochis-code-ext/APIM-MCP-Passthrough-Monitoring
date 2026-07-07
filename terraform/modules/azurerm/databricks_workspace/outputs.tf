output "id" {
  description = "ID of the Databricks workspace"
  value       = azurerm_databricks_workspace.main.id
}

output "name" {
  description = "Name of the Databricks workspace"
  value       = azurerm_databricks_workspace.main.name
}

output "workspace_url" {
  description = "Workspace URL (host for managed MCP endpoints)"
  value       = azurerm_databricks_workspace.main.workspace_url
}
