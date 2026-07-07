<#
.SYNOPSIS
    Deploys the streamlined OAuth 2.0 authorization-server facade for MCP client
    (VS Code) sign-in, in front of Microsoft Entra ID. Run AFTER `terraform apply`
    with auth_mode = "obo".

.DESCRIPTION
    Creates a single root-path APIM API ("oauth") that hosts, at the gateway root:
      GET  /.well-known/oauth-protected-resource   (PRM, RFC 9728)
      GET  /.well-known/oauth-authorization-server  (AS metadata, RFC 8414)
      GET  /authorize                               (302 -> Entra authorize)
      POST /token                                   (proxy -> Entra token)
      POST /register                                (DCR shim -> pre-registered client)
    plus OPTIONS handlers for CORS. Reads all values from Terraform outputs.

    This is a STREAMLINED facade tailored to VS Code + Entra with a pre-registered
    public client. It does not implement CosmosDB-backed dynamic registration, a
    consent page, or session encryption (see the Microsoft AI-Gateway
    mcp-client-authorization lab for the full pattern). PKCE flows end-to-end between
    VS Code and Entra, so no server-side state is stored.

.PARAMETER TerraformDir
    Path to the Terraform dev environment. Defaults to ../../terraform/environments/dev.
#>
param(
    [string]$TerraformDir = (Join-Path $PSScriptRoot "..\..\terraform\environments\dev")
)

$ErrorActionPreference = "Stop"
$api = "2024-05-01"

# az CLI cannot read a request body that begins with a UTF-8 BOM. PowerShell's
# Set-Content emits a BOM in some hosts, so write all body files as UTF-8 (no BOM).
function Write-Utf8NoBom([string]$path, [string]$text) {
    [System.IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-TfOutput([string]$name) {
    return ((terraform -chdir="$TerraformDir" output -raw $name)).TrimStart([char]0xFEFF)
}

# ---- Read configuration from Terraform ----
$sub        = (az account show --query id -o tsv)
$rg         = Get-TfOutput "resource_group_name"
$apim       = Get-TfOutput "apim_name"
$gatewayUrl = Get-TfOutput "apim_gateway_url"
$tenantId   = Get-TfOutput "entra_tenant_id"
$mcpClientId = Get-TfOutput "mcp_client_app_id"
$oauthScope = Get-TfOutput "oauth_scope"
$prmJson    = Get-TfOutput "prm_metadata_json"
$base = "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.ApiManagement/service/$apim"

if ([string]::IsNullOrWhiteSpace($tenantId) -or [string]::IsNullOrWhiteSpace($mcpClientId) -or [string]::IsNullOrWhiteSpace($oauthScope)) {
    throw "Missing OBO config. Ensure auth_mode='obo' and entra_tenant_id / mcp_client_app_id / mcp_api_app_id are set, then re-run 'terraform apply'."
}

Write-Host "Facade issuer (gateway): $gatewayUrl"
Write-Host "Entra tenant:            $tenantId"
Write-Host "Public client (appB):    $mcpClientId"
Write-Host "API scope:               $oauthScope"

# ---- Load + substitute policy files ----
function Get-Policy([string]$file) {
    $xml = (Get-Content (Join-Path $PSScriptRoot $file) -Raw).TrimStart([char]0xFEFF)
    return $xml.Replace("__GATEWAY_URL__", $gatewayUrl).
                Replace("__TENANT_ID__", $tenantId).
                Replace("__MCP_CLIENT_ID__", $mcpClientId).
                Replace("__OAUTH_SCOPE__", $oauthScope)
}

function Put-Rest([string]$url, [hashtable]$props) {
    Write-Utf8NoBom "$env:TEMP\rest-body.json" ($props | ConvertTo-Json -Depth 10)
    # APIM's management API returns a UTF-8 BOM that the az CLI JSON parser rejects
    # (a cosmetic error); the PUT still succeeds, so stderr is suppressed and the
    # facade is verified at the end instead.
    az rest --method put --url $url --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\rest-body.json" 2>$null | Out-Null
}

function Put-OperationPolicy([string]$opId, [string]$xml) {
    Write-Utf8NoBom "$env:TEMP\op-policy.json" (@{ properties = @{ format = "rawxml"; value = $xml } } | ConvertTo-Json)
    az rest --method put --url "$base/apis/oauth/operations/$opId/policies/policy?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\op-policy.json" 2>$null | Out-Null
}

function New-Operation([string]$opId, [string]$displayName, [string]$method, [string]$urlTemplate) {
    Put-Rest "$base/apis/oauth/operations/$opId`?api-version=$api" @{
        properties = @{ displayName = $displayName; method = $method; urlTemplate = $urlTemplate; templateParameters = @() }
    }
}

# ---- 0. Remove the interim standalone PRM API (path '') to free the root path ----
Write-Host "Removing interim oauth-prm API if present..."
try { az rest --method delete --url "$base/apis/oauth-prm?api-version=$api" 2>$null | Out-Null } catch { }

# ---- 1. Root OAuth API (anonymous, path '') ----
Write-Host "Creating root 'oauth' API..."
Put-Rest "$base/apis/oauth`?api-version=$api" @{
    properties = @{ displayName = "OAuth (MCP facade)"; path = ""; protocols = @("https"); subscriptionRequired = $false }
}

# ---- 2. Protected Resource Metadata (RFC 9728) ----
Write-Host "  + GET /.well-known/oauth-protected-resource"
New-Operation "prm-get" "PRM" "GET" "/.well-known/oauth-protected-resource"
$prmPolicy = @"
<policies>
  <inbound>
    <base />
    <return-response>
      <set-status code="200" reason="OK" />
      <set-header name="Content-Type" exists-action="override"><value>application/json</value></set-header>
      <set-header name="Access-Control-Allow-Origin" exists-action="override"><value>*</value></set-header>
      <set-body>$prmJson</set-body>
    </return-response>
  </inbound>
  <backend><base /></backend>
  <outbound><base /></outbound>
  <on-error><base /></on-error>
</policies>
"@
Put-OperationPolicy "prm-get" $prmPolicy

# ---- 3. Authorization Server Metadata (RFC 8414) ----
Write-Host "  + GET /.well-known/oauth-authorization-server"
New-Operation "metadata-get" "AS Metadata" "GET" "/.well-known/oauth-authorization-server"
Put-OperationPolicy "metadata-get" (Get-Policy "oauthmetadata-get.policy.xml")
New-Operation "metadata-options" "AS Metadata (CORS)" "OPTIONS" "/.well-known/oauth-authorization-server"
Put-OperationPolicy "metadata-options" (Get-Policy "cors-options.policy.xml")

# ---- 4. Authorize (302 -> Entra) ----
Write-Host "  + GET /authorize"
New-Operation "authorize" "Authorize" "GET" "/authorize"
Put-OperationPolicy "authorize" (Get-Policy "authorize.policy.xml")

# ---- 5. Token (proxy -> Entra) ----
Write-Host "  + POST /token"
New-Operation "token" "Token" "POST" "/token"
Put-OperationPolicy "token" (Get-Policy "token.policy.xml")
New-Operation "token-options" "Token (CORS)" "OPTIONS" "/token"
Put-OperationPolicy "token-options" (Get-Policy "cors-options.policy.xml")

# ---- 6. Register (DCR shim) ----
Write-Host "  + POST /register"
New-Operation "register" "Register" "POST" "/register"
Put-OperationPolicy "register" (Get-Policy "register.policy.xml")
New-Operation "register-options" "Register (CORS)" "OPTIONS" "/register"
Put-OperationPolicy "register-options" (Get-Policy "cors-options.policy.xml")

Write-Host ""
Write-Host "Verifying endpoints..."
function Test-Endpoint([string]$url, [int]$expected, [string]$label) {
    $code = [int](curl.exe -s -o NUL -w "%{http_code}" $url)
    if ($code -ne $expected) {
        throw "Verification FAILED: $label ($url) returned $code, expected $expected. Re-run and remove '2>`$null' from the az calls in this script to see the underlying error."
    }
    Write-Host "  OK  $label -> $code"
}
Test-Endpoint "$gatewayUrl/.well-known/oauth-protected-resource" 200 "PRM"
Test-Endpoint "$gatewayUrl/.well-known/oauth-authorization-server" 200 "AS metadata"
Test-Endpoint "$gatewayUrl/authorize" 302 "authorize (302 -> Entra)"

Write-Host ""
Write-Host "Done. OAuth facade is live at $gatewayUrl" -ForegroundColor Green
Write-Host "Reload VS Code and start the 'databricks-mcp-apim-obo' server to sign in."
