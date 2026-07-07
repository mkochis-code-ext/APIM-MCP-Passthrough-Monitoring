terraform {
  required_providers {
    time = {
      source = "hashicorp/time"
    }
  }
}

data "azurerm_client_config" "current" {}

# Compute a stable expiration date for the secret (stored in state at creation
# time so it does not drift on subsequent applies). Required by the
# "Secrets should have the specified maximum validity period" policy.
resource "time_offset" "secret_expiry" {
  offset_days = var.secret_validity_days
}

resource "azurerm_key_vault" "main" {
  name                       = var.name
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  purge_protection_enabled   = true
  soft_delete_retention_days = 7
  rbac_authorization_enabled = true
  tags                       = var.tags
}

# Allow the deploying identity to write the secret
resource "azurerm_role_assignment" "deployer" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# Allow the APIM managed identity to read the secret (credential custody)
resource "azurerm_role_assignment" "apim" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.apim_principal_id
}

resource "azurerm_key_vault_secret" "token" {
  name            = var.secret_name
  value           = var.secret_value
  key_vault_id    = azurerm_key_vault.main.id
  content_type    = var.secret_content_type
  expiration_date = time_offset.secret_expiry.rfc3339

  depends_on = [azurerm_role_assignment.deployer]
}
