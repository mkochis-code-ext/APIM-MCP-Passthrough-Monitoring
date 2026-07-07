output "id" {
  description = "ID of the Key Vault"
  value       = azurerm_key_vault.main.id
}

output "name" {
  description = "Name of the Key Vault"
  value       = azurerm_key_vault.main.name
}

output "secret_versionless_id" {
  description = "Versionless data-plane ID of the token secret (for APIM named value)"
  value       = azurerm_key_vault_secret.token.versionless_id
}
