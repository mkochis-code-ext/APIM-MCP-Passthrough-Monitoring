output "id" {
  description = "ID of the API Center service"
  value       = azapi_resource.api_center.id
}

output "name" {
  description = "Name of the API Center service"
  value       = azapi_resource.api_center.name
}

output "principal_id" {
  description = "Object ID of the API Center system-assigned managed identity"
  value       = azapi_resource.api_center.identity[0].principal_id
}
