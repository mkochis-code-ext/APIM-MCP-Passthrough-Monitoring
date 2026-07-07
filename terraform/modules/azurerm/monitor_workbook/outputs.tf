output "id" {
  description = "ID of the Azure Monitor Workbook"
  value       = azurerm_application_insights_workbook.main.id
}

output "name" {
  description = "GUID name of the workbook"
  value       = azurerm_application_insights_workbook.main.name
}
