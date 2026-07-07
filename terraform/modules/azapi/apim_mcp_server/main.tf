# APIM MCP server (passthrough) + server-scoped policy.
#
# No native azurerm resource exists for MCP servers yet. Per Microsoft's official
# guidance, MCP servers are created via the azapi provider against API version
# 2025-09-01-preview, as an API resource with properties.type = "mcp".
# Ref: https://learn.microsoft.com/azure/api-management/manage-mcp-servers-rest-api

terraform {
  required_providers {
    azapi = {
      source = "Azure/azapi"
    }
  }
}

resource "azapi_resource" "mcp_server" {
  type      = "Microsoft.ApiManagement/service/apis@2025-09-01-preview"
  name      = var.mcp_server_id
  parent_id = var.api_management_id

  # The azapi provider's bundled schema does not yet include 2025-09-01-preview.
  # The API version is valid at ARM runtime; disable embedded schema validation so
  # the body passes through. Remove once azapi ships the updated schema.
  schema_validation_enabled = false

  body = {
    properties = {
      type                 = "mcp"
      displayName          = var.display_name
      description          = var.description
      path                 = var.path
      protocols            = ["https"]
      serviceUrl           = var.backend_url
      subscriptionRequired = var.subscription_required
      mcpProperties = {
        transportType = var.transport_type
        endpoints = {
          message = {
            name        = "message"
            uriTemplate = "/mcp"
          }
        }
      }
    }
  }
}

# Server-scoped policy: rate-limit, outbound credential injection, and a trace
# that surfaces the caller's agent-id as a custom dimension in Application Insights.
resource "azapi_resource" "mcp_policy" {
  type      = "Microsoft.ApiManagement/service/apis/policies@2025-09-01-preview"
  name      = "policy"
  parent_id = azapi_resource.mcp_server.id

  schema_validation_enabled = false

  body = {
    properties = {
      format = "rawxml"
      value  = var.policy_xml
    }
  }

  depends_on = [azapi_resource.mcp_server]
}
