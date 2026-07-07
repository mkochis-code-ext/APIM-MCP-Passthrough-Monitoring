locals {
  resource_group_name  = "rg-${var.workload}-${var.environment_prefix}-${var.suffix}"
  law_name             = "log-${var.workload}-${var.environment_prefix}-${var.suffix}"
  appinsights_name     = "appi-${var.workload}-${var.environment_prefix}-${var.suffix}"
  key_vault_name       = "kv-${var.workload}-${var.environment_prefix}-${var.suffix}"
  apim_name            = "apim-${var.workload}-${var.environment_prefix}-${var.suffix}"
  api_center_name      = "apic-${var.workload}-${var.environment_prefix}-${var.suffix}"
  databricks_name      = "dbw-${var.workload}-${var.environment_prefix}-${var.suffix}"
  actual_data_location = var.data_location != "" ? var.data_location : var.location

  obo_secret_named_value = "obo-client-secret"

  # Default APIM gateway hostname (no custom domain). Derived - not the module's computed
  # gateway_url - so it is known at plan time; templatefile() rejects unknown values.
  gateway_url = "https://${local.apim_name}.azure-api.net"

  # ---- Databricks MCP backend ----
  # Split the full Databricks managed-MCP URL into host + path. The MCP passthrough
  # forwards the client's "/mcp" suffix to the backend HOST only, which is NOT the
  # Genie path - so the policy pins the backend host and rewrites the outbound path.
  #   databricks_host: https://adb-<id>.<n>.azuredatabricks.net
  #   databricks_path: /api/2.0/mcp/genie/<space-id>
  databricks_host        = regex("^https?://[^/]+", var.databricks_mcp_url)
  databricks_path        = replace(var.databricks_mcp_url, local.databricks_host, "")
  databricks_oauth_scope = "${var.databricks_audience_app_id}/.default"

  # ---- Foundry MCP backend (second OBO server) ----
  # Microsoft Foundry MCP is a remote, Entra-authenticated MCP server that itself uses
  # OBO. APIM validates the caller, exchanges for a token whose audience is the Foundry
  # resource, and forwards to the endpoint root. See README "Second OBO server: Foundry".
  foundry_backend_host = var.foundry_resource
  foundry_backend_path = "/"
  foundry_oauth_scope  = "${var.foundry_resource}/.default"

  # ---- Microsoft Learn MCP backend (public, no backend auth) ----
  # Microsoft Learn hosts a PUBLIC MCP server that needs no credential. APIM still
  # requires a valid Entra token from the caller (the governance chokepoint) and
  # attributes every call, but strips the Authorization header so nothing is forwarded
  # to the backend - no OBO, no token passthrough. Split the URL into host + rewrite
  # path the same way as the Databricks backend.
  #   learn_host: https://learn.microsoft.com
  #   learn_path: /api/mcp
  learn_backend_host = regex("^https?://[^/]+", var.learn_mcp_url)
  learn_backend_path = replace(var.learn_mcp_url, local.learn_backend_host, "")

  # Optional client-application-ids restriction for the OBO validate-azure-ad-token.
  # Rendered only when mcp_client_app_id is set (otherwise the audience alone gates access).
  client_app_ids_xml = var.mcp_client_app_id != "" ? "<client-application-ids><application-id>${var.mcp_client_app_id}</application-id></client-application-ids>" : ""

  # Protected Resource Metadata (RFC 9728) advertised at
  # <gateway>/.well-known/oauth-protected-resource for MCP client OAuth discovery.
  # authorization_servers points at the APIM OAuth facade (the gateway itself), which
  # brokers the flow to Entra - VS Code cannot use Entra directly as its authorization
  # server (no DCR, metadata shape). See examples/oauth-facade + README OBO steps.
  prm_metadata_json = jsonencode({
    resource                 = "${local.gateway_url}/${var.mcp_path}/mcp"
    authorization_servers    = [local.gateway_url]
    bearer_methods_supported = ["header"]
    scopes_supported         = var.mcp_api_app_id != "" ? ["api://${var.mcp_api_app_id}/mcp.tools"] : []
  })

  # Scope the MCP client requests / the facade forwards to Entra.
  oauth_scope = var.mcp_api_app_id != "" ? "api://${var.mcp_api_app_id}/mcp.tools" : ""

  # ----- Server-scoped OBO policy (rendered from the shared template) -----
  # Both MCP servers share the identical On-Behalf-Of policy - only the backend host,
  # the outbound rewrite path, the OBO scope (target resource), and the per-user cache
  # prefix differ. See templates/obo-mcp-policy.xml.tftpl for the full behaviour:
  # 401 challenge -> validate-azure-ad-token -> per-user rate-limit -> cached OBO
  # exchange (mints a NEW audience-bound token; never passes the caller token through)
  # -> inject the per-user token -> host pin + path rewrite -> App Insights trace.
  mcp_policy_xml = templatefile("${path.module}/templates/obo-mcp-policy.xml.tftpl", {
    gateway_url            = local.gateway_url
    entra_tenant_id        = var.entra_tenant_id
    client_app_ids_xml     = local.client_app_ids_xml
    mcp_api_app_id         = var.mcp_api_app_id
    rate_limit_calls       = var.rate_limit_calls
    rate_limit_period      = var.rate_limit_period
    obo_secret_named_value = local.obo_secret_named_value
    obo_scope              = local.databricks_oauth_scope
    backend_host           = local.databricks_host
    backend_path           = local.databricks_path
    cache_prefix           = "dbx"
    obo_cache_seconds      = var.obo_cache_seconds
  })

  foundry_policy_xml = templatefile("${path.module}/templates/obo-mcp-policy.xml.tftpl", {
    gateway_url            = local.gateway_url
    entra_tenant_id        = var.entra_tenant_id
    client_app_ids_xml     = local.client_app_ids_xml
    mcp_api_app_id         = var.mcp_api_app_id
    rate_limit_calls       = var.rate_limit_calls
    rate_limit_period      = var.rate_limit_period
    obo_secret_named_value = local.obo_secret_named_value
    obo_scope              = local.foundry_oauth_scope
    backend_host           = local.foundry_backend_host
    backend_path           = local.foundry_backend_path
    cache_prefix           = "foundry"
    obo_cache_seconds      = var.obo_cache_seconds
  })

  # Auth-at-APIM, no-backend-auth policy for the public Microsoft Learn MCP server.
  # Same inbound Entra validation + per-user rate-limit + trace as the OBO servers,
  # but strips the Authorization header instead of exchanging it (public backend).
  learn_policy_xml = templatefile("${path.module}/templates/auth-passthrough-mcp-policy.xml.tftpl", {
    gateway_url        = local.gateway_url
    entra_tenant_id    = var.entra_tenant_id
    client_app_ids_xml = local.client_app_ids_xml
    mcp_api_app_id     = var.mcp_api_app_id
    rate_limit_calls   = var.rate_limit_calls
    rate_limit_period  = var.rate_limit_period
    backend_host       = local.learn_backend_host
    backend_path       = local.learn_backend_path
    server_label       = "learn"
  })

  # ----- MCP observability dashboard (Azure Monitor Workbook) -----
  # Every report reads the App Insights `traces` telemetry emitted by the shared OBO
  # policy's <trace> step. Each MCP call writes customDimensions: mcp-server
  # (the cache_prefix, e.g. "dbx"/"foundry"), caller-upn (the user, a friendly name that
  # falls back to caller-oid when no preferred_username/upn/name claim is present), and request-body
  # (the JSON-RPC payload whose params.name is the tool for a tools/call).
  #
  # {User} is the multi-select UPN dropdown parameter (its "All" option expands to every
  # value from the parameter query, so `user in ({User})` matches all when All is picked).
  # {TimeRange:grain} comes from the workbook time-range parameter; report items bind
  # their window to it via timeContextFromParameter, except the fixed last-24h tool report.

  # Populates the User (UPN) dropdown parameter.
  mcp_dashboard_query_user_param = <<-KQL
    traces
    | where message == "MCP tool call through APIM (OBO)"
    | extend upn = tostring(customDimensions["caller-upn"]), oid = tostring(customDimensions["caller-oid"])
    | extend user = iff(isempty(upn) or upn == "n/a", oid, upn)
    | where isnotempty(user)
    | distinct user
    | order by user asc
  KQL

  # Time chart: MCP requests over time, one series per MCP server.
  mcp_dashboard_query_timechart = <<-KQL
    traces
    | where message == "MCP tool call through APIM (OBO)"
    | extend mcpServer = tostring(customDimensions["mcp-server"]),
             upn = tostring(customDimensions["caller-upn"]),
             oid = tostring(customDimensions["caller-oid"])
    | extend user = iff(isempty(upn) or upn == "n/a", oid, upn)
    | where isnotempty(mcpServer) and user in ({User})
    | summarize Requests = count() by bin(timestamp, {TimeRange:grain}), mcpServer
    | order by timestamp asc
  KQL

  # Report 1: which MCP servers each user has called (friendly name + Entra object id).
  mcp_dashboard_query_servers_by_user = <<-KQL
    traces
    | where message == "MCP tool call through APIM (OBO)"
    | extend mcpServer = tostring(customDimensions["mcp-server"]),
             upn = tostring(customDimensions["caller-upn"]),
             oid = tostring(customDimensions["caller-oid"])
    | extend user = iff(isempty(upn) or upn == "n/a", oid, upn)
    | where isnotempty(user) and user in ({User})
    | summarize Requests = count(), LastUsed = max(timestamp) by user, ObjectId = oid, mcpServer
    | project user, ObjectId, mcpServer, Requests, LastUsed
    | order by user asc, Requests desc
  KQL

  # Report 2 (grid): requests per tool per MCP server over the last 24 hours.
  mcp_dashboard_query_tools_24h = <<-KQL
    traces
    | where timestamp > ago(24h)
    | where message == "MCP tool call through APIM (OBO)"
    | extend mcpServer = tostring(customDimensions["mcp-server"]),
             upn = tostring(customDimensions["caller-upn"]),
             oid = tostring(customDimensions["caller-oid"]),
             body = tostring(customDimensions["request-body"])
    | extend user = iff(isempty(upn) or upn == "n/a", oid, upn)
    | where user in ({User})
    | extend method = tostring(parse_json(body).method),
             tool = tostring(parse_json(body).params.name)
    | where method == "tools/call" and isnotempty(tool)
    | summarize Requests = count() by mcpServer, tool
    | order by mcpServer asc, Requests desc
  KQL

  # Report 2 (bar chart): same last-24h data collapsed to one bar per server/tool.
  mcp_dashboard_query_tools_24h_chart = <<-KQL
    traces
    | where timestamp > ago(24h)
    | where message == "MCP tool call through APIM (OBO)"
    | extend mcpServer = tostring(customDimensions["mcp-server"]),
             upn = tostring(customDimensions["caller-upn"]),
             oid = tostring(customDimensions["caller-oid"]),
             body = tostring(customDimensions["request-body"])
    | extend user = iff(isempty(upn) or upn == "n/a", oid, upn)
    | where user in ({User})
    | extend method = tostring(parse_json(body).method),
             tool = tostring(parse_json(body).params.name)
    | where method == "tools/call" and isnotempty(tool)
    | summarize Requests = count() by ServerTool = strcat(mcpServer, " / ", tool)
    | order by Requests desc
  KQL

  mcp_dashboard_data_json = jsonencode({
    version = "Notebook/1.0"
    items = [
      {
        type = 1
        content = {
          json = "# MCP Observability\nRequests routed through APIM to the MCP servers (On-Behalf-Of). Source: Application Insights `traces` emitted by the APIM OBO policy. Use the **User** and **Time range** filters below. The tool report is always the last 24 hours."
        }
        name = "title"
      },
      {
        type = 9
        content = {
          version = "KqlParameterItem/1.0"
          parameters = [
            {
              id         = "8f1e0b10-0000-4a00-9a00-00000000t001"
              version    = "KqlParameterItem/1.0"
              name       = "TimeRange"
              label      = "Time range"
              type       = 4
              isRequired = true
              typeSettings = {
                selectableValues = [
                  { durationMs = 3600000 },
                  { durationMs = 14400000 },
                  { durationMs = 43200000 },
                  { durationMs = 86400000 },
                  { durationMs = 172800000 },
                  { durationMs = 604800000 },
                  { durationMs = 2592000000 }
                ]
                allowCustom = true
              }
              value = { durationMs = 86400000 }
            },
            {
              id                      = "8f1e0b10-0000-4a00-9a00-00000000u002"
              version                 = "KqlParameterItem/1.0"
              name                    = "User"
              label                   = "User"
              type                    = 2
              isRequired              = true
              multiSelect             = true
              quote                   = "'"
              delimiter               = ","
              query                   = local.mcp_dashboard_query_user_param
              queryType               = 0
              resourceType            = "microsoft.insights/components"
              crossComponentResources = [module.application_insights.id]
              typeSettings = {
                additionalResourceOptions = ["value::all"]
                showDefault               = false
              }
              value = ["value::all"]
            }
          ]
          style        = "pills"
          queryType    = 0
          resourceType = "microsoft.insights/components"
        }
        name = "parameters"
      },
      {
        type = 3
        content = {
          version                  = "KqlItem/1.0"
          query                    = local.mcp_dashboard_query_timechart
          size                     = 0
          title                    = "MCP requests over time by server"
          timeContextFromParameter = "TimeRange"
          queryType                = 0
          resourceType             = "microsoft.insights/components"
          crossComponentResources  = [module.application_insights.id]
          visualization            = "timechart"
        }
        name = "requests-over-time"
      },
      {
        type = 3
        content = {
          version                  = "KqlItem/1.0"
          query                    = local.mcp_dashboard_query_servers_by_user
          size                     = 0
          title                    = "MCP servers used per user"
          timeContextFromParameter = "TimeRange"
          queryType                = 0
          resourceType             = "microsoft.insights/components"
          crossComponentResources  = [module.application_insights.id]
          visualization            = "table"
        }
        name = "servers-by-user"
      },
      {
        type = 3
        content = {
          version                 = "KqlItem/1.0"
          query                   = local.mcp_dashboard_query_tools_24h
          size                    = 0
          title                   = "Requests per tool per MCP server (last 24h)"
          queryType               = 0
          resourceType            = "microsoft.insights/components"
          crossComponentResources = [module.application_insights.id]
          visualization           = "table"
        }
        name = "tools-last-24h"
      },
      {
        type = 3
        content = {
          version                 = "KqlItem/1.0"
          query                   = local.mcp_dashboard_query_tools_24h_chart
          size                    = 0
          title                   = "Tool usage by server (last 24h)"
          queryType               = 0
          resourceType            = "microsoft.insights/components"
          crossComponentResources = [module.application_insights.id]
          visualization           = "barchart"
        }
        name = "tools-last-24h-chart"
      }
    ]
    "$schema" = "https://github.com/Microsoft/Application-Insights-Workbooks/blob/master/schema/workbook.json"
  })
}

# ---------- Foundation ----------
module "resource_group" {
  source = "../modules/azurerm/resource_group"

  name     = local.resource_group_name
  location = var.location
  tags     = var.tags
}

module "log_analytics_workspace" {
  source = "../modules/azurerm/log_analytics_workspace"

  name                = local.law_name
  location            = var.location
  resource_group_name = module.resource_group.name
  tags                = var.tags
}

module "application_insights" {
  source = "../modules/azurerm/application_insights"

  name                = local.appinsights_name
  location            = var.location
  resource_group_name = module.resource_group.name
  workspace_id        = module.log_analytics_workspace.id
  tags                = var.tags
}

# ---------- API Management ----------
module "api_management" {
  source = "../modules/azurerm/api_management"

  name                = local.apim_name
  location            = var.location
  resource_group_name = module.resource_group.name
  publisher_name      = var.publisher_name
  publisher_email     = var.publisher_email
  sku_name            = var.apim_sku_name
  tags                = var.tags
}

# App Insights logger + global diagnostic (body_bytes = 0 => MCP-safe)
module "apim_logger" {
  source = "../modules/azurerm/apim_logger"

  api_management_name                    = module.api_management.name
  resource_group_name                    = module.resource_group.name
  application_insights_id                = module.application_insights.id
  application_insights_connection_string = module.application_insights.connection_string
}

module "apim_diagnostic" {
  source = "../modules/azurerm/apim_diagnostic"

  resource_group_name = module.resource_group.name
  api_management_name = module.api_management.name
  logger_id           = module.apim_logger.id
}

# MCP observability dashboard: two reports (MCP servers per user, and requests per
# tool per MCP server in the last 24h) over the App Insights traces the OBO policy emits.
module "mcp_dashboard" {
  source = "../modules/azurerm/monitor_workbook"

  display_name        = "MCP Observability - ${var.workload}-${var.environment_prefix}"
  location            = var.location
  resource_group_name = module.resource_group.name
  source_id           = module.application_insights.id
  data_json           = local.mcp_dashboard_data_json
  tags                = var.tags
}

# ---------- Credential custody (Key Vault + named value) ----------
# Holds the OBO client secret (the middle-tier app registration's secret). There is
# no standing shared data credential in OBO mode - each caller's Databricks token is
# minted per-request via the On-Behalf-Of exchange.
module "key_vault" {
  source = "../modules/azurerm/key_vault"

  name                = local.key_vault_name
  location            = var.location
  resource_group_name = module.resource_group.name
  apim_principal_id   = module.api_management.principal_id
  secret_name         = local.obo_secret_named_value
  secret_value        = var.obo_client_secret
  tags                = var.tags
}

module "apim_named_value" {
  source = "../modules/azurerm/apim_named_value"

  name                = local.obo_secret_named_value
  display_name        = local.obo_secret_named_value
  resource_group_name = module.resource_group.name
  api_management_name = module.api_management.name
  key_vault_secret_id = module.key_vault.secret_versionless_id
}

# ---------- API Center (discovery plane) ----------
module "api_center" {
  source = "../modules/azapi/api_center"

  name              = local.api_center_name
  resource_group_id = module.resource_group.id
  location          = var.location
  tags              = var.tags
}

# API Center's managed identity reads the APIM inventory for the sync integration.
resource "azurerm_role_assignment" "apic_reads_apim" {
  scope                = module.api_management.id
  role_definition_name = "API Management Service Reader Role"
  principal_id         = module.api_center.principal_id
}

# APIM -> API Center integration (API source): continuously syncs every APIM API -
# including the MCP servers (Databricks/Foundry/Learn, even though they are created
# out-of-band via az rest) - into the API Center inventory. Replaces the manual
# portal "Register an asset -> MCP server" step; runtime URLs point at the APIM
# gateway (the governance chokepoint) by construction.
module "api_center_api_source" {
  source = "../modules/azapi/api_center_api_source"

  name              = "apim-sync"
  api_center_id     = module.api_center.id
  api_management_id = module.api_management.id

  # RBAC must exist before ARM validates the integration. If the first apply
  # races role-assignment propagation (403), re-run terraform apply.
  depends_on = [azurerm_role_assignment.apic_reads_apim]
}

# ---------- Optional Databricks workspace ----------
module "databricks_workspace" {
  source = "../modules/azurerm/databricks_workspace"
  count  = var.create_databricks_workspace ? 1 : 0

  name                = local.databricks_name
  location            = var.location
  resource_group_name = module.resource_group.name
  tags                = var.tags
}

# ---------- APIM MCP server (created out-of-band) ----------
# The MCP passthrough server itself is NOT created by Terraform. The live
# 2025-09-01-preview ARM contract on the APIM instance silently drops
# `mcpProperties.transportType`, so an ARM/azapi-created API never functions as a
# passthrough (empty tools/list, 500 on tools/call, blank base URL in the portal).
# The portal "Expose an existing MCP server" wizard - and the equivalent az rest
# script in the README - create a working server (Backend entity + endpoint). The
# reference module remains at modules/azapi/apim_mcp_server for when the RP matures.
#
# Terraform still owns everything the server depends on: the APIM instance, the
# Key Vault-backed named value, diagnostics, and the server policy (exposed as the
# `mcp_server_policy_xml` output). See README "Create the MCP server".
