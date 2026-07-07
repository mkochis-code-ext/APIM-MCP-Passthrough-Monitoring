# API Center <- APIM integration (API source).
#
# Links the APIM instance to API Center so that every API in APIM - including
# MCP servers (properties.type = "mcp") - is continuously synchronized into the
# API Center inventory. Sync is one-way (APIM -> API Center): it creates an
# "Azure API Management" environment plus a deployment per API, and picks up
# new/changed/deleted MCP servers automatically (typically within minutes, up to
# 24h). This replaces the manual portal "Register an asset -> MCP server" step;
# runtime URLs in the inventory are the APIM gateway endpoints by construction.
# Ref: https://learn.microsoft.com/azure/api-center/synchronize-api-management-apis
#
# Prerequisite (assigned by the caller): the API Center system-assigned managed
# identity must hold the "API Management Service Reader Role" on the APIM
# instance. If the first apply races RBAC propagation and ARM returns a 403,
# simply re-run terraform apply.

terraform {
  required_providers {
    azapi = {
      source = "Azure/azapi"
    }
  }
}

resource "azapi_resource" "api_source" {
  type = "Microsoft.ApiCenter/services/workspaces/apiSources@2024-06-01-preview"
  name = var.name

  # API Center auto-creates the "default" workspace; the integration lives there.
  parent_id = "${var.api_center_id}/workspaces/default"

  # Preview API version may not be in azapi's bundled schema; pass the body
  # through to ARM (same pattern as the other azapi modules in this repo).
  schema_validation_enabled = false

  body = {
    properties = {
      azureApiManagementSource = {
        resourceId = var.api_management_id
      }
      # MCP servers carry no OpenAPI definition worth importing by default.
      importSpecification  = var.import_specification
      targetLifecycleStage = var.target_lifecycle_stage
    }
  }
}
