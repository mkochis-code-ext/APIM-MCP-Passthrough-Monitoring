# APIM MCP Observability Demo - Terraform

Provisions the in-path **governance + per-user identity** stack that shows how inserting **Azure API Management (APIM)** into the MCP request path gives a customer full observability **and per-user access control** over every MCP tool call - without changing the GitHub Copilot developer experience.

**Demo flow:** GitHub Copilot (VS Code) -> Azure API Center (discovery) -> APIM AI Gateway (auth + observability chokepoint) -> Azure Databricks managed MCP server.

Every caller authenticates with their **Microsoft Entra ID** identity. APIM validates the token, performs an OAuth 2.0 **On-Behalf-Of (OBO)** exchange to mint a **per-user** Databricks token, and forwards the request. Databricks sees the real user and enforces that user's Unity Catalog / Genie permissions. There is **no shared data credential** - the vendor secret in Key Vault only brokers tokens.

---

## Architecture

```mermaid
sequenceDiagram
    participant C as VS Code (MCP client)
    participant F as APIM OAuth facade
    participant M as APIM MCP server
    participant A as Entra ID
    participant D as Databricks (Genie MCP)

    Note over C,F: First run - discovery + sign-in
    C->>M: MCP request, no token
    M-->>C: 401 + WWW-Authenticate (resource_metadata=.../.well-known/oauth-protected-resource)
    C->>F: GET /.well-known/oauth-protected-resource + /.well-known/oauth-authorization-server
    F-->>C: metadata (authorize/token/register at the APIM gateway)
    C->>F: POST /register (DCR shim) -> returns the VS Code client id
    C->>F: GET /authorize -> 302 to Entra
    C->>A: OAuth 2.1 + PKCE sign-in (scope api://<api-app>/mcp.tools)
    A-->>C: user token (aud = api://<api-app>)

    Note over C,D: Every tool call
    C->>M: MCP request + Bearer user-token
    M->>M: validate-azure-ad-token (log oid/upn), rate-limit by oid
    M->>A: OBO exchange (assertion=user-token, scope=AzureDatabricks/.default)
    A-->>M: NEW token (aud = AzureDatabricks, sub = the user)
    M->>D: MCP request + Bearer per-user token
    D-->>M: response (only rows this user may see)
    M-->>C: MCP response
```

**Two tokens, two trust boundaries.** APIM never forwards the caller's token to Databricks (no token passthrough). It uses the caller's token plus its own client secret to have Entra mint a *distinct* token whose audience is Azure Databricks and whose subject is the calling user.

---

## What this deploys

| Resource | Provider | Module |
|---|---|---|
| Resource Group | azurerm | `modules/azurerm/resource_group` |
| Log Analytics workspace | azurerm | `modules/azurerm/log_analytics_workspace` |
| Application Insights (workspace-based) | azurerm | `modules/azurerm/application_insights` |
| API Management (Developer/BasicV2, system-assigned identity, **TLS 1.2-only / weak ciphers disabled**) | azurerm | `modules/azurerm/api_management` |
| APIM -> App Insights logger | azurerm | `modules/azurerm/apim_logger` |
| APIM global diagnostic (**`body_bytes = 0`**, MCP-safe) | azurerm | `modules/azurerm/apim_diagnostic` |
| Key Vault + **OBO client secret** + APIM access policy | azurerm | `modules/azurerm/key_vault` |
| APIM named value (`obo-client-secret`, Key Vault-backed) | azurerm | `modules/azurerm/apim_named_value` |
| Azure Databricks workspace (optional) | azurerm | `modules/azurerm/databricks_workspace` |
| **APIM MCP servers (passthrough)** | **manual / `az rest`** | Databricks Genie + **Microsoft Foundry** (OBO) + **Microsoft Learn** (auth-only, public backend) - created out-of-band ([Create the MCP server](#3-create-the-mcp-server), [Foundry](#adding-another-obo-server-microsoft-foundry-example), [Learn](#adding-a-passthrough-server-with-no-backend-auth-microsoft-learn-example)) |
| **MCP server policies** | Terraform (output) | shared OBO template -> `mcp_server_policy_xml` (Databricks) + `foundry_server_policy_xml`; auth-passthrough template -> `learn_server_policy_xml` (Learn) |
| **OAuth authorization-server facade** | **`az rest` / script** | [examples/oauth-facade](examples/oauth-facade) - lets the VS Code client sign in (covers both servers) |
| **API Center service** (system-assigned identity) | **azapi** | `modules/azapi/api_center` |
| **API Center <- APIM integration** (auto-syncs all APIM APIs incl. MCP servers into the inventory) + **API Management Service Reader** role assignment | **azapi** / azurerm | `modules/azapi/api_center_api_source` |

### Coverage: what is / isn't Terraform-able

- **Native `azurerm` (the bulk of the stack):** RG, Log Analytics, App Insights, APIM, logger, diagnostic, Key Vault, named value, Databricks workspace.
- **`azapi` provider:** API Center service (`Microsoft.ApiCenter/services@2024-03-01`) and the **APIM integration** (`Microsoft.ApiCenter/services/workspaces/apiSources@2024-06-01-preview`) that auto-syncs the MCP servers into the API Center inventory.
- **Terraform-rendered, applied out-of-band:** the MCP server **policy** (`mcp_server_policy_xml`) and the Protected Resource Metadata (`prm_metadata_json`).
- **Manual (portal / `az rest` / scripts):**
  1. The **MCP passthrough server** - the live `2025-09-01-preview` ARM contract silently drops `mcpProperties.transportType`, so a Terraform-created MCP API never behaves as a passthrough. Use the portal wizard or the `az rest` script.
  2. The **OAuth facade** (authorize/token/register/.well-known) - VS Code cannot use Entra directly as its authorization server.
  3. The **Entra app registrations** + **consent** + **Databricks SCIM/grants** (identities).
  4. The **Databricks Genie Space** and the **VS Code client config**.

Net: the auditable infrastructure and the governance/OBO policy are IaC; the preview MCP-server resource, the OAuth facade, the identities, and the discovery/client config are created out-of-band.

---

## Folder structure

```
terraform/
├── environments/dev/        # Provider config, random suffix, tfvars
├── project/                 # Orchestration: names + module wiring + OBO policies
│   └── templates/           # Shared OBO policy template (rendered per MCP server)
└── modules/
    ├── azurerm/             # Native modules
    └── azapi/               # MCP server + API Center
examples/
├── mcp.json                 # VS Code / GitHub Copilot client config (Databricks + Foundry)
└── oauth-facade/            # OAuth authorization-server facade (policies + deploy script)
```

---

## Prerequisites

- **Terraform >= 1.5**, **Azure CLI** (`az login` against your MCAPS subscription), **PowerShell 7**.
- Providers (auto-installed on `init`): `hashicorp/azurerm ~> 4.0`, `Azure/azapi ~> 2.0`, `hashicorp/random ~> 3.0`.
- A **Databricks workspace** with a **managed MCP endpoint** (a Genie Space). The endpoint URL **must include the Genie space ID as the last path segment**: `https://adb-<id>.<n>.azuredatabricks.net/api/2.0/mcp/genie/<space-id>`. Omitting it makes Databricks return `NOT_FOUND: Space with id mcp not found`.
- **Databricks SCIM provisioning from Entra** so callers map to real Databricks users, plus per-user Unity Catalog / Genie grants (see [Identities](#identities-microsoft-entra-id--databricks)).
- **Two Entra app registrations** (see [Identities](#identities-microsoft-entra-id--databricks)). Creating them needs app-registration rights; granting tenant-wide consent needs a **directory admin** (a per-user fallback is documented).
- Permission to create the resources above in the target subscription.

---

## Deployment runbook (from scratch)

The clean end-to-end sequence. Each step links to its detailed instructions below; the order respects the dependencies noted at the end.

1. **Authenticate** — `az login` and pin the target subscription ([details](#1-authenticate-to-azure)).
2. **Create the Entra identities** — the two app registrations, link them via `knownClientApplications`, create the API app's client secret ([details](#identities-microsoft-entra-id--databricks)). Record `entra_tenant_id`, `mcp_api_app_id`, `mcp_client_app_id`, `obo_client_secret`.
3. **Prepare Databricks** — create the [Genie Space](#1-create-a-databricks-genie-space) (note the **space ID**) and set up [SCIM provisioning + per-user grants](#databricks---user-provisioning--grants).
4. **Fill in `terraform.tfvars`** — `subscription_id`, `databricks_mcp_url` (with the space ID), the four Entra values from step 2, `mcp_server_id` (the api-id you'll create in step 6), and `publisher_email` ([details](#3-fill-in-your-variables-file)).
5. **Provision the infrastructure** — `terraform init && terraform plan && terraform apply` ([details](#4-init-plan-apply)). Budget ~30–45 min for APIM on `Developer_1`.
6. **Create the MCP server + apply the OBO policy** — run the [`az rest` script](#3-create-the-mcp-server) (**Option B** guarantees the api-id matches `mcp_server_id`); `subscriptionRequired = false`.
7. **Deploy the OAuth façade** — `../../examples/oauth-facade/deploy-oauth-facade.ps1` ([details](#4-deploy-the-oauth-authorization-server-facade)). It self-verifies (`PRM → 200`, `AS metadata → 200`, `authorize → 302`).
8. **Grant consent** — admin-consent both apps, or the per-user grant fallback ([details](#consent)).
9. **Verify the MCP servers in API Center** — registration is automatic via the APIM sync integration ([details](#5-verify-the-mcp-servers-in-api-center-automatic)).
10. **Connect VS Code** and complete the browser sign-in ([details](#6-connect-vs-code)). Optionally publish the API Center portal and switch to [registry-driven discovery](#7-discover-the-servers-through-api-center-optional) instead of a hand-edited `mcp.json`.
11. **Verify** — generate traffic and check the [per-user telemetry](#show-the-observability). Any failure maps to a row in [Troubleshooting](#troubleshooting).

> **Dependencies:** steps 6–7 need the Terraform outputs from step 5; the façade's discovery needs the MCP server to exist (for the `401` challenge); consent (8) needs the apps from step 2. Databricks provisioning (3) can happen any time before you test in VS Code (10). Everything except the `terraform apply` in step 5 is out-of-band because the preview MCP RP, the OAuth surface, and the Entra/Databricks identities aren't reliably Terraform-able (see [Coverage](#coverage-what-is--isnt-terraform-able)).

---

## Quick start

### 1. Authenticate to Azure

```bash
az login
az account set --subscription "<your-subscription-id>"
az account show   # confirm the right subscription
```

### 2. Set up the Entra identities

Follow [Identities](#identities-microsoft-entra-id--databricks) to create the two app registrations, link them, and record their IDs/secret. You'll need `entra_tenant_id`, `mcp_api_app_id`, `mcp_client_app_id`, and `obo_client_secret` for the tfvars.

### 3. Fill in your variables file

```bash
cd terraform/environments/dev
cp terraform.tfvars.example terraform.tfvars
```

`terraform.tfvars` is git-ignored (it holds a secret). Set at minimum:

- **`subscription_id`** - the target subscription GUID.
- **`databricks_mcp_url`** - the managed MCP endpoint URL **including the Genie space ID**.
- **`entra_tenant_id`** - your Entra tenant GUID.
- **`mcp_api_app_id`** - the **API app** (OBO middle-tier) client ID.
- **`mcp_client_app_id`** - the **VS Code client** app client ID.
- **`obo_client_secret`** - the API app's client secret (stored in Key Vault, never exposed to callers).
- **`mcp_server_id`** - the **actual** APIM api-id of the MCP server once created (see the [api-id gotcha](#3-create-the-mcp-server)).
- **`publisher_email`** - APIM admin contact.

### 4. Init, plan, apply

```bash
terraform init
terraform plan
terraform apply
```

If Key Vault or the named value fails on the first apply due to RBAC propagation timing, re-run `terraform apply`.

> State is local by default. For team use add an `azurerm` backend to `environments/dev/main.tf` and re-run `terraform init`.

### Key outputs after apply

- **`mcp_server_url`** - the APIM MCP endpoint (`https://<apim>.azure-api.net/databricks/mcp`); goes into `.vscode/mcp.json`.
- **`mcp_server_policy_xml`** - the rendered OBO policy. Apply with `terraform output -raw mcp_server_policy_xml` (see [Create the MCP server](#3-create-the-mcp-server)).
- **`mcp_server_id`, `mcp_backend_host`, `mcp_backend_path`** - consumed by the `az rest` server-creation script.
- **`prm_metadata_json`, `prm_well_known_url`, `oauth_scope`, `entra_tenant_id`, `mcp_client_app_id`** - consumed by the OAuth facade deploy script.
- **`mcp_named_value_name`** - the Key Vault-backed named value (`obo-client-secret`) to `refreshSecret` after rotation.
- **`apim_name`, `application_insights_name`, `api_center_name`, `key_vault_name`** - resource names (with the random suffix).

---

## Identities (Microsoft Entra ID + Databricks)

OBO requires **two** Entra app registrations plus Databricks user provisioning. Create the apps under **Entra ID -> App registrations**.

### App A - the API app (OBO middle-tier) -> `mcp_api_app_id`

1. **Register** an app, e.g. `apim-mcp-api`. Record its **Application (client) ID** -> `mcp_api_app_id`, and your **Directory (tenant) ID** -> `entra_tenant_id`.
2. **Expose an API** -> set **Application ID URI** to `api://<mcp_api_app_id>` -> **Add a scope** `mcp.tools` (admins and users can consent).
3. **Certificates & secrets** -> **New client secret** -> copy the **value** -> `obo_client_secret`.
4. **API permissions** -> **Add a permission** -> **APIs my organization uses** -> **AzureDatabricks** (`2ff814a6-3304-4ab8-85cb-cd0e6f879c1d`) -> **Delegated** -> **user_impersonation** -> **Add**. This lets APIM request an OBO token for Databricks on behalf of the user.

> **App A owns the secret and the Databricks permission.** In `terraform.tfvars`, `mcp_api_app_id` = this app and `obo_client_secret` = this app's secret. A common mistake is swapping `mcp_api_app_id` and `mcp_client_app_id` - if the OBO exchange fails with `AADSTS7000215 (invalid client secret)`, verify the secret belongs to `mcp_api_app_id` and that `api://<mcp_api_app_id>` is the app that **exposes** `mcp.tools`.

### App B - the VS Code public client -> `mcp_client_app_id`

1. **Register** an app, e.g. `vscode-mcp-client`. Record its **Application (client) ID** -> `mcp_client_app_id`.
2. **Authentication** -> **Add a platform** -> **Mobile and desktop applications** -> add redirect URIs `http://localhost` and `http://127.0.0.1` -> enable **Allow public client flows**. Missing this surfaces as `AADSTS500113: No reply address is registered for the application` after sign-in.
   ```powershell
   az ad app update --id <app-B> --public-client-redirect-uris "http://localhost" "http://127.0.0.1" --set isFallbackPublicClient=true
   ```
3. **API permissions** -> **Add a permission** -> **My APIs** -> select **App A** -> **Delegated** -> `mcp.tools` -> **Add**.

### Link the two apps (combined consent)

Set `knownClientApplications` on **App A** to include **App B**. This makes Entra prompt the user, during the client sign-in, to consent to *both* the client->API and the API->Databricks permissions at once - the OBO middle-tier can't prompt for consent itself.

```powershell
$oidA = az ad app show --id <app-A> --query id -o tsv
$body = '{"api":{"knownClientApplications":["<app-B>"]}}'
[System.IO.File]::WriteAllText("$env:TEMP\kca.json", $body, (New-Object System.Text.UTF8Encoding($false)))
az rest --method patch --url "https://graph.microsoft.com/v1.0/applications/$oidA" --headers "Content-Type=application/json" --body "@$env:TEMP\kca.json"
```

### Consent

Both permission legs (client->`mcp.tools`, middle-tier->Databricks `user_impersonation`) need consent.

- **Tenant-wide (preferred, needs a directory admin):**
  ```powershell
  az ad app permission admin-consent --id <app-B>   # client -> mcp.tools
  az ad app permission admin-consent --id <app-A>   # middle-tier -> Databricks
  ```
- **Per-user fallback (if you are not an admin but your tenant allows user consent):** the sign-in prompt (with `knownClientApplications` set) may let you consent for yourself. If the OBO leg is still missing, create the delegated grant directly - this works even when `admin-consent` returns `Authorization_RequestDenied`:
  ```powershell
  $gtok = az account get-access-token --resource https://graph.microsoft.com --query accessToken -o tsv
  $clientSpId = az ad sp show --id <app-A> --query id -o tsv                 # middle-tier SP
  $dbxSpId    = az ad sp show --id 2ff814a6-3304-4ab8-85cb-cd0e6f879c1d --query id -o tsv  # well-known AzureDatabricks first-party app
  $me         = az ad signed-in-user show --query id -o tsv
  $body = "{`"clientId`":`"$clientSpId`",`"consentType`":`"Principal`",`"principalId`":`"$me`",`"resourceId`":`"$dbxSpId`",`"scope`":`"user_impersonation`"}"
  [System.IO.File]::WriteAllText("$env:TEMP\grant.json", $body, (New-Object System.Text.UTF8Encoding($false)))
  az rest --method post --url "https://graph.microsoft.com/v1.0/oauth2PermissionGrants" -H "Authorization: Bearer $gtok" -H "Content-Type: application/json" --data "@$env:TEMP\grant.json"
  ```
  A `Principal` grant is per-user; each developer self-consents once (or an admin grants `AllPrincipals` tenant-wide).

### Databricks - user provisioning + grants

1. **Provision users into Databricks via SCIM** from Entra (the **Azure Databricks SCIM Provisioning Connector** enterprise app, or the account-console SCIM connector). The token's `oid`/`upn` must map to a real Databricks principal or Databricks returns `403`.
2. Grant each user (or an Entra group) **Unity Catalog** privileges (catalog/schema/table `SELECT`) and **Genie space** access. This is the per-user boundary OBO enforces.

---

## Manual steps (after `terraform apply`)

Terraform has already provisioned APIM, Key Vault, the `obo-client-secret` named value, diagnostics, and rendered the policy + PRM. Complete these out-of-band.

### 1. Create a Databricks Genie Space

In the Databricks workspace, create a **Genie Space** so the managed MCP endpoint has tools to expose. Note the **space ID** and confirm `databricks_mcp_url` ends with it (`.../api/2.0/mcp/genie/<space-id>`). A missing/wrong space ID is the most common cause of `404` / empty tool list.

### 2. (Identities) - done in [Identities](#identities-microsoft-entra-id--databricks)

Make sure the two app registrations, `knownClientApplications`, consent, and Databricks SCIM/grants are in place before testing.

### 3. Create the MCP server

> **Why manual?** The `2025-09-01-preview` ARM contract silently drops `mcpProperties.transportType`, so a Terraform/`azapi`-created MCP API never functions as a passthrough. Use the portal wizard or the `az rest` script.

#### Option A - Portal wizard

APIM -> **APIs -> MCP servers -> + Create MCP server -> Expose an existing MCP server**. Base URL = your full Databricks Genie URL (with the space ID); Transport = **Streamable HTTP**; Base path = `databricks`; **Subscription required = No** (callers use a Bearer token).

#### Option B - `az rest` script (run from `terraform/environments/dev`)

```powershell
$sub   = "<your-subscription-id>"
$rg    = terraform output -raw resource_group_name
$apim  = terraform output -raw apim_name
$mcpId = terraform output -raw mcp_server_id      # must match the ACTUAL api-id
$mpath = "databricks"
$bhost = terraform output -raw mcp_backend_host
$gpath = terraform output -raw mcp_backend_path
$api   = "2025-09-01-preview"
$base  = "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.ApiManagement/service/$apim"

# 1. Backend entity pointing at the Databricks host
$backendId = "$mcpId-backend"
[System.IO.File]::WriteAllText("$env:TEMP\mcp-backend.json", (@{ properties = @{ url = $bhost; protocol = "http" } } | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/backends/$backendId?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\mcp-backend.json"

# 2. MCP passthrough server (subscriptionRequired = false)
[System.IO.File]::WriteAllText("$env:TEMP\mcp-server.json", (@{ properties = @{
  type = "mcp"; displayName = "Databricks MCP Server (via APIM)"
  description = "Passthrough MCP server fronting an Azure Databricks managed MCP endpoint."
  path = $mpath; protocols = @("https"); subscriptionRequired = $false
  backendId = $backendId
  mcpProperties = @{ endpoints = @{ mcp = @{ uriTemplate = $gpath } } }
} } | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$mcpId?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\mcp-server.json"
```

> **`backendId` is the backend *name*, not its full ARM resource ID.** APIM resolves `backendId` against the backend entity name (e.g. `databricks-mcp-backend`); passing the full `.../backends/<name>` URL fails with `Backend Entity '...' not found`.

> **The MCP server's api-id must match `mcp_server_id`.** The portal wizard may auto-generate a different id (e.g. a typo like `databrick-mcp` vs `databricks-mcp`). Routing is by **path** (`databricks`), so the server works, but the policy-apply targets by **api-id** - a mismatch silently applies the policy to a nonexistent API. Set `mcp_server_id` in tfvars to the **actual** api-id. List ids with:
> ```powershell
> $tok = az account get-access-token --resource https://management.azure.com --query accessToken -o tsv
> curl.exe -s "$base/apis?api-version=$api" -H "Authorization: Bearer $tok" | ConvertFrom-Json | ForEach-Object { $_.value.name }
> ```
> (Use `curl` for ARM GETs - the az CLI can throw a cosmetic `Unexpected UTF-8 BOM` error parsing APIM management responses even though the call succeeded.)

#### Apply the server policy

```powershell
# -join collapses PowerShell's line-array capture into ONE string (else ConvertTo-Json
# emits a JSON array and APIM rejects the policy with a misleading "missing )" error).
# WriteAllText avoids a UTF-8 BOM, which the az CLI cannot read from a --body file.
$xml  = (terraform output -raw mcp_server_policy_xml) -join "`n"
$body = @{ properties = @{ format = "rawxml"; value = $xml } } | ConvertTo-Json
[System.IO.File]::WriteAllText("$env:TEMP\mcp-policy.json", $body, (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$mcpId/policies/policy?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\mcp-policy.json"
```

The policy: 401 challenge (WWW-Authenticate -> PRM) → `validate-azure-ad-token` (audience `api://<mcp_api_app_id>`) → per-user rate-limit → **OBO exchange** (cached per user) → inject the per-user Databricks token → host pin + path rewrite → trace (`caller-oid`/`caller-upn`). On OBO failure it returns a **`502`** with the raw Entra error body (so you see the real `AADSTS…` code).

After rotating the secret (or if the named value looks stale), refresh it:

```powershell
az rest --method post --url "$base/namedValues/obo-client-secret/refreshSecret?api-version=$api"
```

### 4. Deploy the OAuth authorization-server facade

VS Code's MCP client can't use Entra directly as its authorization server (no Dynamic Client Registration; wrong metadata shape) - it falls back to `https://<gateway>/authorize` and gets a **404**. The [examples/oauth-facade](examples/oauth-facade) facade makes APIM the authorization server it discovers, brokering to Entra. PKCE flows end-to-end between VS Code and Entra, so no session storage/consent page/CosmosDB is needed (unlike the full [AI-Gateway lab](https://github.com/Azure-Samples/AI-Gateway/tree/main/labs/mcp-client-authorization)).

It publishes at the gateway root: `GET /.well-known/oauth-protected-resource`, `GET /.well-known/oauth-authorization-server`, `GET /authorize` (302 -> Entra), `POST /token` (proxy -> Entra), `POST /register` (DCR shim -> App B).

```powershell
az account set --subscription "<your-subscription-id>"
../../examples/oauth-facade/deploy-oauth-facade.ps1
```

The script reads the Terraform outputs, removes any interim PRM API, creates the single root `oauth` API with all endpoints, and verifies them (`PRM -> 200`, `AS metadata -> 200`, `authorize -> 302`). It suppresses the cosmetic az CLI BOM tracebacks and checks over HTTP instead.

### 5. Verify the MCP servers in API Center (automatic)

Registration is automatic: Terraform links the APIM instance to API Center as an **API source** (`modules/azapi/api_center_api_source`), so every APIM API - including the MCP servers created out-of-band via `az rest` - synchronizes into the inventory continuously (typically within minutes, up to 24h). The synced runtime URLs are the **APIM** gateway endpoints, so discovery never bypasses the governance chokepoint. Verify under Portal -> your API Center -> **Inventory -> Assets**; grab the registry endpoint under **Discover -> MCP Registry** if you want clients to discover the servers through API Center. Because the servers are created *after* the first `terraform apply`, they appear in API Center on the next sync cycle - no re-apply needed.

### 6. Connect VS Code

Copy [examples/mcp.json](examples/mcp.json) to your repo's `.vscode/mcp.json` and set the `url` to the `mcp_server_url` output - no headers, no key:

```jsonc
{
  "servers": {
    "databricks-mcp-apim": {
      "type": "http",
      "url": "https://<apim-name>.azure-api.net/databricks/mcp"
    }
  }
}
```

Start the server. VS Code hits the `401` + `WWW-Authenticate`, reads the PRM doc, fetches the facade's AS metadata, calls `/register` (gets App B's client id), then opens a browser sign-in against Entra (OAuth 2.1 + PKCE). After consent it attaches the token automatically. Switch Copilot Chat to **Agent** mode -> **Tools** -> enable the Databricks tools.

### 7. Discover the servers through API Center (optional)

Hand-editing `mcp.json` works, but API Center can replace it with **registry-driven discovery**: developers find the sanctioned MCP servers in the organizational catalog instead of copying URLs around. API Center is design-time only - every runtime URL it advertises is the **APIM** gateway endpoint (guaranteed by the sync integration), so auth, OBO, rate-limiting, and observability are untouched.

**Prerequisite - publish the API Center portal (data plane).** The registry endpoints are data-plane and gated by the portal setup: Portal -> your API Center -> **API Center portal** -> **Configure Entra ID** (Quick setup) -> **Save + publish**. Catalog access is Entra-gated - grant users the **Azure API Center Data Reader** role on the API Center. This layers *discovery* access control on top of the *runtime* access control APIM already enforces.

Three ways to consume the catalog from VS Code:

1. **Private MCP gallery (best for teams).** API Center exposes an [MCP-registry-spec endpoint](https://learn.microsoft.com/azure/api-center/register-discover-mcp-server#configure-mcp-registry-metadata):

   ```
   https://<api-center-name>.data.<region>.azure-apicenter.ms/workspaces/default/v0.1/servers
   ```

   Point VS Code at it with the `chat.mcp.gallery.serviceUrl` setting (user `settings.json`, or pushed org-wide via enterprise policy). **MCP: Browse MCP Servers** then lists the synced servers, and installing one writes the client config automatically. Registering a new MCP server in APIM -> it syncs to API Center -> it appears for every developer, with zero client-config churn.

2. **API Center portal "Install in VS Code".** Developers browse the portal site, see the MCP server tiles (tool schemas plus a built-in test console under **Documentation -> Run tool**), and click install - it deep-links into VS Code and adds the server to their `mcp.json`. Lowest setup cost, per-developer opt-in.

3. **API Center's own MCP server (meta-discovery).** API Center itself exposes an MCP server at `https://<api-center-name>.data.<region>.azure-apicenter.ms/mcp` with `mcp_registry_search` / `mcp_registry_fetch` tools. Add *that one* server to `mcp.json` and Copilot can search the catalog conversationally ("what MCP servers do we have for Databricks?") and fetch endpoints on demand. See [Discover APIs with the Azure API Center MCP server](https://learn.microsoft.com/azure/api-center/discover-catalog-mcp-server).

Optionally enrich what the registry returns: under **Discover -> MCP Registry -> + Configure**, map API Center [custom metadata](https://learn.microsoft.com/azure/api-center/metadata#custom-metadata) (e.g., auth pattern, data classification, owning team) into the `_meta` section of registry responses so MCP clients see the governance context alongside the endpoint.

---

## Show the observability

Generate traffic (run a Copilot agent prompt that calls a tool), then:

- **APIM -> Monitoring -> Metrics:** metric `Requests`, split by Response Code.
- **App Insights -> Transaction Search / Application Map:** each tool call is a `request`; the outbound Databricks call is a `dependency`.
- **App Insights -> Logs (KQL):**

```kusto
requests
| where timestamp > ago(30m)
| where url has "/mcp" or name has "mcp"
| project timestamp, name, url, resultCode, duration, client_IP
| order by timestamp desc
```

```kusto
// Every tool call attributed to a verified Entra identity
traces
| where message == "MCP tool call through APIM (OBO)"
| extend callerUpn = tostring(customDimensions["caller-upn"]),
         callerOid = tostring(customDimensions["caller-oid"])
| project timestamp, callerUpn, callerOid, operation_Name
| order by timestamp desc
```

Because Databricks receives a **per-user** token, the same activity is *also* attributed to the user in Databricks' own **Unity Catalog audit logs / Genie query history** - end-to-end attribution across both planes. Rate-limiting is per user (`counter-key` = `oid`); trip it (more than `rate_limit_calls` in `rate_limit_period`) to show a per-identity `429`.

---

## Adding another OBO server (Microsoft Foundry example)

The OBO policy is a single shared template ([terraform/project/templates/obo-mcp-policy.xml.tftpl](terraform/project/templates/obo-mcp-policy.xml.tftpl)) rendered once per MCP server. Fronting **any** remote, Entra-protected MCP server is then mostly config - only the OBO target resource, the backend host, the outbound rewrite path, and a per-user cache prefix differ. Terraform ships a second server out of the box: **Microsoft Foundry MCP** (`https://mcp.ai.azure.com`), a cloud-hosted, Entra-authenticated MCP server that itself uses OBO and enforces per-user Foundry **project RBAC**. Tools: models, knowledge, evaluation.

### What Terraform already renders

`foundry_server_policy_xml` (same OBO behaviour as Databricks) plus `foundry_server_url`, `foundry_server_id`, `foundry_backend_host`, `foundry_oauth_scope`. The values were discovered from the Foundry MCP server's own Protected Resource Metadata:

| Parameter | Value |
|---|---|
| Resource app ID (OBO audience) | `fcdfa2de-b65b-4b54-9a1c-81c8a18282d9` (well-known Microsoft Foundry MCP first-party app) |
| Resource URI (`foundry_resource`) | `https://mcp.ai.azure.com` |
| OBO scope | `https://mcp.ai.azure.com/.default` |
| App A delegated permission to grant | `Foundry.Mcp.Tools` |
| Backend / rewrite | host `https://mcp.ai.azure.com`, path `/` (endpoint root) |

Only **one browser sign-in** is needed for both servers - they share App A's audience (`api://<mcp_api_app_id>`), the same OAuth façade, and VS Code discovers auth via the **root PRM fallback** (the per-path `/<server>/.well-known/oauth-protected-resource` challenge that APIM's MCP layer emits is not served, so the client falls back to the root PRM the façade serves).

### 1. Grant App A the Foundry permission + consent (admin-required)

> **This step needs a Microsoft Entra directory admin.** The Foundry MCP resource is a first-party multi-tenant app whose **service principal must be provisioned in your tenant** before you can grant to it - a non-admin gets `Insufficient privileges to complete the operation`.

```powershell
# Admin: provision the Foundry MCP resource SP in the tenant (admin-consent also auto-provisions it)
az ad sp create --id fcdfa2de-b65b-4b54-9a1c-81c8a18282d9

# Register the delegated permission on App A, then grant admin consent (App A -> Foundry.Mcp.Tools)
$scopeId = az ad sp show --id fcdfa2de-b65b-4b54-9a1c-81c8a18282d9 --query "oauth2PermissionScopes[?value=='Foundry.Mcp.Tools'].id | [0]" -o tsv
az ad app permission add --id <app-A> --api fcdfa2de-b65b-4b54-9a1c-81c8a18282d9 --api-permissions "$scopeId=Scope"
az ad app permission admin-consent --id <app-A>
```

If your tenant allows user consent, a non-admin can instead use the per-user `oauth2PermissionGrant` fallback from [Consent](#consent) (`resourceId` = the Foundry SP, `scope` = `Foundry.Mcp.Tools`) - **but only after** an admin has provisioned the SP with `az ad sp create` above.

### 2. Create the Foundry MCP server + apply the policy

Same `az rest` pattern as [Create the MCP server](#3-create-the-mcp-server), from `terraform/environments/dev`:

```powershell
$sub = "<your-subscription-id>"; $rg = terraform output -raw resource_group_name; $apim = terraform output -raw apim_name
$fid = terraform output -raw foundry_server_id            # foundry-mcp
$fhost = terraform output -raw foundry_backend_host       # https://mcp.ai.azure.com
$api = "2025-09-01-preview"
$base = "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.ApiManagement/service/$apim"

# Backend
[System.IO.File]::WriteAllText("$env:TEMP\f-backend.json", (@{ properties = @{ url = $fhost; protocol = "http" } } | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/backends/$fid-backend?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\f-backend.json"

# Server (backendId = the backend NAME; uriTemplate = "/" the endpoint root)
[System.IO.File]::WriteAllText("$env:TEMP\f-server.json", (@{ properties = @{
  type = "mcp"; displayName = "Foundry MCP Server (via APIM)"
  description = "Passthrough MCP server fronting the Microsoft Foundry MCP endpoint."
  path = "foundry"; protocols = @("https"); subscriptionRequired = $false
  backendId = "$fid-backend"; mcpProperties = @{ endpoints = @{ mcp = @{ uriTemplate = "/" } } }
} } | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$fid?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\f-server.json"

# Policy (-join + BOM-free, as always)
$fxml = (terraform output -raw foundry_server_policy_xml) -join "`n"
[System.IO.File]::WriteAllText("$env:TEMP\f-policy.json", (@{ properties = @{ format = "rawxml"; value = $fxml } } | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$fid/policies/policy?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\f-policy.json"
```

### 3. Connect it in VS Code

The provided [examples/mcp.json](examples/mcp.json) already lists both servers (`databricks-mcp-apim`, `foundry-mcp-apim`). Set the `url`s to your gateway and start `foundry-mcp-apim` - the sign-in from the Databricks server is reused. A `502` with `AADSTS65001` means the Foundry consent (step 1) hasn't been granted yet.

### Adding a third server

Point a new `*_resource` at any Entra-protected remote MCP endpoint (read its `/.well-known/oauth-protected-resource` to get the resource + scope), render the shared template with that scope/host/cache-prefix, grant App A the resource's delegated permission, and create the passthrough server. No façade or sign-in changes.

---

## Adding a passthrough server with no backend auth (Microsoft Learn example)

Not every backend needs a brokered credential. Some MCP servers are **public** - the value of putting them behind APIM is the **inbound** governance chokepoint (Entra sign-in, per-user rate-limit, per-identity telemetry), not backend auth. The public **Microsoft Learn MCP server** (`https://learn.microsoft.com/api/mcp`) is one: it takes no credential.

Terraform renders a second policy template ([terraform/project/templates/auth-passthrough-mcp-policy.xml.tftpl](terraform/project/templates/auth-passthrough-mcp-policy.xml.tftpl)) for this case. It is the OBO policy **minus the token exchange**: 401 challenge -> `validate-azure-ad-token` (audience `api://<mcp_api_app_id>`) -> per-user rate-limit -> **delete the inbound `Authorization` header** (the caller's Entra token never leaves APIM) -> host pin + path rewrite -> the same App Insights trace (so Learn shows up in the observability workbook alongside the OBO servers). Callers still authenticate; the backend just never sees a token. No app registration, secret, consent, or OBO permission is involved.

### What Terraform already renders

`learn_server_policy_xml` plus `learn_server_url`, `learn_server_id`, `learn_backend_host` (`https://learn.microsoft.com`), and `learn_backend_path` (`/api/mcp`). Override the endpoint with `learn_mcp_url` / the route with `learn_path` in tfvars if needed.

### Create the Learn MCP server + apply the policy

Same `az rest` pattern as the OBO servers, from `terraform/environments/dev` - but **no** named value / secret is involved:

```powershell
$sub = "<your-subscription-id>"; $rg = terraform output -raw resource_group_name; $apim = terraform output -raw apim_name
$lid   = terraform output -raw learn_server_id       # learn-mcp
$lhost = terraform output -raw learn_backend_host    # https://learn.microsoft.com
$lpath = terraform output -raw learn_backend_path    # /api/mcp
$api   = "2025-09-01-preview"
$base  = "https://management.azure.com/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.ApiManagement/service/$apim"

# Backend
[System.IO.File]::WriteAllText("$env:TEMP\l-backend.json", (@{ properties = @{ url = $lhost; protocol = "http" } } | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/backends/$lid-backend?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\l-backend.json"

# Server (backendId = the backend NAME; uriTemplate = the Learn MCP path)
[System.IO.File]::WriteAllText("$env:TEMP\l-server.json", (@{ properties = @{
  type = "mcp"; displayName = "Learn MCP Server (via APIM)"
  description = "Passthrough MCP server fronting the public Microsoft Learn MCP endpoint (auth at APIM, no backend credential)."
  path = "learn"; protocols = @("https"); subscriptionRequired = $false
  backendId = "$lid-backend"; mcpProperties = @{ endpoints = @{ mcp = @{ uriTemplate = $lpath } } }
} } | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$lid?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\l-server.json"

# Policy (-join + BOM-free, as always)
$lxml = (terraform output -raw learn_server_policy_xml) -join "`n"
[System.IO.File]::WriteAllText("$env:TEMP\l-policy.json", (@{ properties = @{ format = "rawxml"; value = $lxml } } | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
az rest --method put --url "$base/apis/$lid/policies/policy?api-version=$api" --headers "Content-Type=application/json" "If-Match=*" --body "@$env:TEMP\l-policy.json"
```

### Connect it in VS Code

[examples/mcp.json](examples/mcp.json) already lists `learn-mcp-apim`. Set its `url` to `<gateway>/learn/mcp` and start it - the sign-in from the other servers is reused (same audience + façade). Because Learn's backend takes no token, there is no Databricks/Foundry-style consent step; a valid Entra sign-in is all that gates access. A `401` at the gateway just means you're not signed in yet; there is no `502` path because there is no OBO exchange.

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| VS Code opens `https://<gateway>/authorize?...` -> **404** | Facade not deployed; client fell back to the resource origin | Run [deploy-oauth-facade.ps1](examples/oauth-facade/deploy-oauth-facade.ps1); verify both `/.well-known/*` return JSON |
| `AADSTS500113: No reply address is registered` after sign-in | App B has no loopback redirect URIs | Register `http://localhost` + `http://127.0.0.1` as **public client** on App B, enable public client flows |
| `initialize` hangs / loops | Policy validates the wrong audience, or applied to the wrong api-id | Confirm `mcp_server_id` = the real api-id; re-apply the policy (with `-join`); confirm the token audience is `api://<mcp_api_app_id>` |
| APIM policy PUT -> `ValidationError: missing closing ")"` (parens are balanced) | `terraform output -raw` captured as a string array -> JSON array body | Use `(terraform output -raw ...) -join "`n"` before `ConvertTo-Json` |
| az CLI -> `Unexpected UTF-8 BOM` on `az rest` | APIM management API returns a BOM the az JSON parser rejects (the write also needs a BOM-free body) | Write bodies with `[System.IO.File]::WriteAllText(..., UTF8Encoding($false))`; read ARM GETs with `curl` |
| MCP call -> **`502`** with `AADSTS65001` / consent error | Middle-tier lacks Databricks consent | Admin-consent App A, or create the per-user `oauth2PermissionGrant` (see [Consent](#consent)) |
| MCP call -> **`502`** with `AADSTS7000215` | Wrong client secret (apps swapped) | `obo_client_secret` must belong to `mcp_api_app_id` (the app that exposes `mcp.tools`) |
| Databricks -> `403` after OBO succeeds | Caller not SCIM-provisioned or lacks Genie/UC grant | Provision the user via SCIM; grant Unity Catalog + Genie access |
| `az ad app permission admin-consent` -> `Authorization_RequestDenied` | You're not a directory admin | Ask an admin, or use the per-user grant fallback in [Consent](#consent) |
| Creating an MCP server -> `Backend Entity '...' not found` | `backendId` was set to the full ARM URL | Use the backend **name** (e.g. `foundry-mcp-backend`), not `.../backends/<name>` |
| Foundry -> `az ad sp create` fails `Insufficient privileges` | The Foundry MCP resource SP isn't in your tenant and you're not an admin | An admin runs `az ad sp create --id fcdfa2de-…` (or `admin-consent`, which auto-provisions it) |
| Foundry MCP call -> **`502`** `AADSTS65001` | App A not consented for `Foundry.Mcp.Tools` | See [Adding another OBO server](#adding-another-obo-server-microsoft-foundry-example) step 1 |
| `terraform output ... not found` | Output defined in `project/` but not re-exported by `environments/dev/` | Add the output to `environments/dev/outputs.tf` and re-`apply` |

---

## Notes & caveats

- **`body_bytes = 0` is deliberate.** Logging response bodies at the global scope buffers responses and breaks MCP streaming. The `apim_diagnostic` module pins all `*_request`/`*_response` body_bytes to 0. Never reference `context.Response.Body` in MCP policies; request-body logging (used for the `request-body` trace dimension) is buffered per JSON-RPC request and is MCP-safe.
- **Credential custody.** There is **no standing shared data credential**. Key Vault holds only the App A client secret used to broker per-user tokens; each caller's data access is scoped to their own Databricks identity. Developers never hold the vendor credential.
- **No token passthrough.** The inbound Entra token is never forwarded to Databricks. The OBO exchange mints a *distinct*, audience-bound token carrying the user's identity - satisfying the MCP spec's confused-deputy / token-passthrough prohibitions.
- **Per-user onboarding is a hard dependency.** A user with no Databricks SCIM identity or no Genie/UC grant gets a `403` by design.
- **OBO token cache.** Exchanged tokens are cached per user for `obo_cache_seconds` (default 3000s ≈ 50 min). Keep it below the Entra access-token lifetime.
- **The OAuth facade is streamlined**, tuned for VS Code + Entra with a pre-registered public client and end-to-end PKCE. For multiple/unknown client types or a consent screen, adopt the full [AI-Gateway lab](https://github.com/Azure-Samples/AI-Gateway/tree/main/labs/mcp-client-authorization) pattern.
- **RBAC propagation.** Key Vault uses Azure RBAC. The deployer gets **Key Vault Secrets Officer**, the APIM identity **Key Vault Secrets User**. If the secret write or named-value resolution fails on first apply, re-run `terraform apply`.
- **Preview API + `transportType` gap.** The MCP server uses `2025-09-01-preview`; a Terraform `PUT` drops `mcpProperties.transportType`, so create the server via the portal wizard or the `az rest` script. A reference module is kept at `modules/azapi/apim_mcp_server` for when the RP matures.
- **Backend path rewrite is required.** APIM's MCP passthrough forwards the client's `/mcp` suffix to the backend **host** only, not the Genie path. The policy's `set-backend-service` + `rewrite-uri` pin the host and rewrite the outbound path to `/api/2.0/mcp/genie/<space-id>` (both derived from `databricks_mcp_url`).
- **APIM tier.** `Developer_1` is the cheapest MCP-capable tier. Consumption is **not** supported; `BasicV2_1` provisions faster.
- **Gateway TLS hardening.** The `api_management` module disables SSL 3.0 / TLS 1.0 / TLS 1.1 and the weak SHA-1 / CBC / RSA-key-exchange / 3DES cipher suites on both the frontend and backend listeners, leaving TLS 1.2 with the modern ECDHE-GCM suites (always on, not configurable). These custom properties apply only to the classic tiers (Developer/Basic/Standard/Premium); the V2 tiers already enforce TLS 1.2, so the module skips the block for them.
- **`azapi` v2 syntax.** MCP/API Center modules use the HCL-object `body = { ... }` form (azapi >= 2.0).

## Cleanup

```bash
cd terraform/environments/dev
terraform destroy
```

Out-of-band resources (the MCP server, the `oauth` facade API, the Entra app registrations, and the per-user consent grant) are not managed by Terraform - remove them manually if desired. The API Center inventory entries are owned by the Terraform-managed APIM integration and are deleted with it.

## References

### GitHub Copilot / VS Code

- [Use MCP servers in VS Code](https://code.visualstudio.com/docs/copilot/chat/mcp-servers) - the client-side `mcp.json` configuration and auth flow

### Azure API Management (AI Gateway)

- [MCP servers in Azure API Management](https://learn.microsoft.com/azure/api-management/mcp-server-overview) - passthrough and export MCP server concepts
- [Manage MCP servers with the REST API](https://learn.microsoft.com/azure/api-management/manage-mcp-servers-rest-api) - the `az rest` pattern used to create servers out-of-band
- [`validate-azure-ad-token` policy](https://learn.microsoft.com/azure/api-management/validate-azure-ad-token-policy) - inbound Entra token validation in both policy templates
- [Named values (Key Vault-backed)](https://learn.microsoft.com/azure/api-management/api-management-howto-properties) - how the OBO client secret is referenced without ever appearing in policy XML
- [Integrate Application Insights with APIM](https://learn.microsoft.com/azure/api-management/api-management-howto-app-insights) - the logger/diagnostic pipeline behind the per-user telemetry
- [AI-Gateway labs (Azure-Samples)](https://github.com/Azure-Samples/AI-Gateway) - the full MCP client-authorization lab the streamlined OAuth facade is derived from

### Identity (Microsoft Entra ID)

- [OAuth 2.0 On-Behalf-Of flow](https://learn.microsoft.com/entra/identity-platform/v2-oauth2-on-behalf-of-flow) - the token exchange APIM performs per user
- [Register an application](https://learn.microsoft.com/entra/identity-platform/quickstart-register-app) - App A / App B setup

### Azure Databricks

- [Managed MCP servers on Databricks](https://learn.microsoft.com/azure/databricks/generative-ai/mcp/managed-mcp) - the Genie MCP endpoint fronted by APIM
- [AI/BI Genie spaces](https://learn.microsoft.com/azure/databricks/genie/) - creating the Genie space backing the MCP server
- [SCIM provisioning from Microsoft Entra ID](https://learn.microsoft.com/azure/databricks/admin/users-groups/scim/aad) - mapping caller identities to Databricks users
- [Unity Catalog privileges](https://learn.microsoft.com/azure/databricks/data-governance/unity-catalog/manage-privileges/) - the per-user data-access boundary OBO enforces

### Azure API Center (discovery)

- [Register and discover MCP servers in API Center](https://learn.microsoft.com/azure/api-center/register-discover-mcp-server) - the private MCP registry endpoint
- [Synchronize APIs from API Management](https://learn.microsoft.com/azure/api-center/synchronize-api-management-apis) - the auto-sync integration Terraform provisions
- [Discover APIs with the API Center MCP server](https://learn.microsoft.com/azure/api-center/discover-catalog-mcp-server) - conversational meta-discovery from Copilot

### Observability & IaC

- [Azure Workbooks overview](https://learn.microsoft.com/azure/azure-monitor/visualize/workbooks-overview) - the per-user observability workbook
- [Terraform `azurerm` provider](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs) - core resources (APIM, Key Vault, App Insights, Databricks workspace)
- [Terraform `azapi` provider](https://registry.terraform.io/providers/Azure/azapi/latest/docs) - preview-API resources (API Center, APIM-sync integration)
