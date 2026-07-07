# Azure API Center service.
#
# No native azurerm resource exists for API Center; it is created via the azapi
# provider. NOTE: registering an MCP-server *asset* (kind = "mcp") directly is
# still not expressible in the published ARM API - instead, the inventory is
# populated automatically via the APIM integration (API source) in
# modules/azapi/api_center_api_source, which syncs every APIM API (including
# MCP servers) into API Center.
# Ref: https://learn.microsoft.com/azure/api-center/register-discover-mcp-server

terraform {
  required_providers {
    azapi = {
      source = "Azure/azapi"
    }
  }
}

resource "azapi_resource" "api_center" {
  type      = "Microsoft.ApiCenter/services@2024-03-01"
  name      = var.name
  parent_id = var.resource_group_id
  location  = var.location

  # The azapi bundled schema for 2024-03-01 omits the `sku` property, but the ARM
  # runtime rejects the request without it ("A valid Sku is required"). Disable the
  # embedded schema validation so the body passes through to ARM.
  schema_validation_enabled = false

  # System-assigned identity: used by the APIM integration (API source) to read
  # the APIM inventory ("API Management Service Reader Role" on the APIM instance).
  identity {
    type = "SystemAssigned"
  }

  body = {
    sku = {
      name = "Free"
    }
    properties = {}
  }

  tags = var.tags
}
