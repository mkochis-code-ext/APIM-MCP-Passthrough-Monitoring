terraform {
  required_version = ">= 1.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id
  features {}
}

provider "azapi" {}

# Generate random suffix for uniqueness
resource "random_string" "suffix" {
  length  = 3
  special = false
  upper   = false
}

locals {
  suffix = random_string.suffix.result
  tags = merge(
    var.tags,
    {
      Environment = var.environment_prefix
      ManagedBy   = "Terraform"
    }
  )
}

module "project" {
  source = "../../project"

  environment_prefix = var.environment_prefix
  suffix             = local.suffix
  tags               = local.tags
  workload           = var.workload
  location           = var.location
  data_location      = var.data_location

  publisher_name  = var.publisher_name
  publisher_email = var.publisher_email
  apim_sku_name   = var.apim_sku_name

  mcp_server_id      = var.mcp_server_id
  mcp_path           = var.mcp_path
  databricks_mcp_url = var.databricks_mcp_url
  mcp_transport_type = var.mcp_transport_type

  foundry_server_id = var.foundry_server_id
  foundry_path      = var.foundry_path
  foundry_resource  = var.foundry_resource

  learn_server_id = var.learn_server_id
  learn_path      = var.learn_path
  learn_mcp_url   = var.learn_mcp_url

  entra_tenant_id            = var.entra_tenant_id
  mcp_api_app_id             = var.mcp_api_app_id
  mcp_client_app_id          = var.mcp_client_app_id
  obo_client_secret          = var.obo_client_secret
  databricks_audience_app_id = var.databricks_audience_app_id
  obo_cache_seconds          = var.obo_cache_seconds

  rate_limit_calls  = var.rate_limit_calls
  rate_limit_period = var.rate_limit_period

  create_databricks_workspace = var.create_databricks_workspace
}
