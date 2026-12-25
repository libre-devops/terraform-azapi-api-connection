<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure API Connection

Logic App API connections (`Microsoft.Web/connections`) through azapi, with managed identity and
oAuth authentication and the access policies a Logic App Standard needs.

[![CI](https://github.com/libre-devops/terraform-azapi-api-connection/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azapi-api-connection/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azapi-api-connection?sort=semver&label=release)](https://github.com/libre-devops/terraform-azapi-api-connection/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azapi-api-connection)](./LICENSE)

---

## Overview

API connections are the credential half of every Logic App connector. This module manages them
through azapi, so a connection can use managed identity auth or the oAuth consent flow, and a
portal consent does not show up as a diff:

- **Managed identity auth.** `use_managed_identity = true` sets `parameterValueType =
  "Alternative"`: no credentials stored, the consuming Logic App presents its identity. This is
  the shape Sentinel playbooks should use.
- **oAuth without stored secrets.** A named `parameter_value_set` creates the connection
  unauthenticated; a human consents once in the portal, and because parameter values are ignored
  after create, the consent sticks instead of being reverted on the next apply.
- **Key-based connectors still work.** Secret values ride in a separate sensitive
  `parameter_values` variable keyed by connection name (the definitions stay printable), next to
  inline non-secret and custom parameter values; a check flags secret entries that the chosen auth
  shape would ignore.
- **Managed APIs by short name.** `managed_api_name = "office365"` resolves against the
  subscription and region; a full `managed_api_id` binds custom connectors.
- **Consumption and Standard.** Connections are V1 (Logic App Consumption) by default.
  `kind = "V2"` builds a Logic App Standard connection, with the access policies that let
  the app's identity use it and an output that drops straight into the
  [logic-app-standard-workflows](https://github.com/libre-devops/terraform-azapi-logic-app-standard-workflows)
  module's `managed_api_connections`.

Requires Terraform >= 1.17, azapi >= 2.0, and azurerm >= 5.0 (for its client-side
`parse_resource_id` function only). Pairs with the sentinel-automation-rule module (playbooks) and
any Logic App deployment.

## Usage

```hcl
module "api_connection" {
  source  = "libre-devops/api-connection/azapi"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  api_connections = {
    "azuresentinel-mi" = {
      managed_api_name     = "azuresentinel"
      use_managed_identity = true
    }

    "office365-oauth" = {
      managed_api_name    = "office365"
      parameter_value_set = { name = "oauthMI" }
    }

    "azureblob-key" = {
      managed_api_name            = "azureblob"
      non_secret_parameter_values = { accountName = "stldouksprd001" }
    }
  }

  parameter_values = {
    "azureblob-key" = {
      accountName = "stldouksprd001"
      accessKey   = module.storage.primary_access_keys["stldouksprd001"]
    }
  }
}
```

## Logic App Standard (V2 connections)

A Logic App Standard does not use the connections a Consumption app uses. Microsoft documents two
connection kinds, and the differences decide what the module creates:

| | Consumption (`kind = "V1"`, the default) | Standard (`kind = "V2"`) |
|---|---|---|
| Request body | no `kind` | `kind = "V2"` |
| Runtime URL | none | `properties.connectionRuntimeUrl`, which the app's `connections.json` points at |
| Access policies | none: the module rejects them at plan | required: one per identity that uses the connection |
| How the app finds it | the workflow's `$connections` parameter | an entry in `connections.json`, named by `referenceName` |

Managed identity auth is the same request on both kinds: `use_managed_identity = true` sends
`parameterValueType = "Alternative"` for connectors with a single authentication type, and a
connector with several takes `parameter_value_set = { name = "managedIdentityAuth" }`. Microsoft
lists the managed connectors that accept a managed identity (Azure Blob Storage, Key Vault,
Monitor Logs, Service Bus, Microsoft Sentinel and others) in
[Authenticate with managed identities](https://learn.microsoft.com/azure/logic-apps/authenticate-with-managed-identity).

An access policy (`Microsoft.Web/connections/accessPolicies`) grants one principal the right to
use the connection. For a Standard app that is the app's managed identity: the app authenticates to
the connection with it, which is what the `ManagedServiceIdentity` authentication in
`connections.json` means, whatever the connection itself uses to reach its target. Each policy is
named by the principal's object id, as Microsoft's templates name it, and `tenant_id` defaults to
the tenant azapi authenticates to (read through `azapi_client_config` only when a policy exists).

```hcl
module "logic_app_standard" {
  source  = "libre-devops/logic-app-standard/azurerm"
  version = "~> 5.1"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  logic_apps = {
    "logic-ldo-uks-prd-001" = {}
  }
}

module "api_connection" {
  source  = "libre-devops/api-connection/azapi"
  version = "~> 5.1"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  api_connections = {
    "azuresentinel" = {
      managed_api_name     = "azuresentinel"
      kind                 = "V2"
      use_managed_identity = true

      access_policies = {
        "logic-ldo-uks-prd-001" = {
          object_id = module.logic_app_standard.identity_principal_ids["logic-ldo-uks-prd-001"].system_assigned
        }
      }
    }
  }
}

module "logic_app_workflows" {
  source  = "libre-devops/logic-app-standard-workflows/azapi"
  version = "~> 5.1"

  logic_app_id = module.logic_app_standard.logic_app_ids["logic-ldo-uks-prd-001"]

  # A deployment-package account of its own with an existing private container, never the app's
  # runtime storage (see that module's README).
  package_storage = {
    storage_account_id = module.package_storage.ids["stldouksprdpkg001"]
    container_name     = "deployments"
  }

  # Name, connection id, managed API id and runtime URL for every V2 connection, in the shape this
  # input takes. A workflow action names its connection as {"referenceName": "azuresentinel"}.
  managed_api_connections = module.api_connection.standard_managed_api_connections

  workflows = {
    "incident-ack" = {
      definition = templatefile("${path.module}/templates/incident-ack.json.tftpl", {
        workspace_id = module.law.workspace_ids["log-ldo-uks-prd-001"]
      })
    }
  }
}
```

- **`standard_managed_api_connections`** holds the V2 connections only, keyed by connection name,
  which becomes the `referenceName`. Rename on the way through with a `for` expression if the
  workflows use other names. `managed_identity_auth` is always `true`: Azure expects
  `ManagedServiceIdentity` there, and the access policy is what makes it work. The output waits for
  the access policies, so the workflow content is deployed after the app is granted its connections.
- **`connection_runtime_urls`** maps every connection to its runtime URL (null for V1), for callers
  writing `connections.json` themselves.
- **Managed identity to the target needs more in `connections.json`.** For a connection that
  reaches its target with a managed identity (`use_managed_identity`), Microsoft's
  `connections.json` entry also carries `connectionProperties.authentication`, with
  `type = "ManagedServiceIdentity"` and the target's `audience` (for example
  `https://vault.azure.net` for Key Vault). That block belongs to whatever writes
  `connections.json`, not to the connection resource; check that your writer emits it.
- **A V2 connection with no access policy** plans, and the `v2_connections_have_access_policies`
  check warns: nothing can use it until a policy is granted, here or elsewhere.
- **Keep `schema_validation_enabled` off for V2.** azapi's embedded 2016-06-01 connections schema
  has no `kind` and refuses the V2 body. azapi has no schema for access policies at all, so they are
  never schema validated.
- **One connection, one kind.** A Consumption workflow needs a V1 connection and a Standard app a
  V2 one, so give the Standard app its own V2 connection under a new key rather than changing
  `kind` on a connection a Consumption app already uses. Changing `kind` in place has not been
  tested against ARM.
- **Private networking.** Managed connectors are hosted by Microsoft, outside your network, and
  the runtime URL is an `azure-apihub.net` endpoint. Microsoft's guidance for a Standard app with
  VNet integration is that the network must allow outbound connections to the managed connector IP
  addresses for the region, or managed connectors stop working, and that managed webhook (push)
  triggers cannot call into a private network
  ([Secure traffic between Standard workflows and virtual networks](https://learn.microsoft.com/azure/logic-apps/secure-single-tenant-workflow-virtual-network-private-endpoint)).
  For a fully private app (an App Service Environment v3, or all outbound traffic routed through a
  firewall), allow that egress, or use built-in (service provider) connectors where one exists. This
  module creates no private endpoints.

## Upgrading from 5.0.x to 5.1.0

Nothing changes for an existing caller. Every 5.0.x connection is V1, the default, and a V1
connection sends the same request body as 5.0.x (no `kind`) and exports the same response fields,
so an existing connection plans no change. No access policy is created and no client config is read
unless `access_policies` is set. The `v1_body_unchanged` test pins the exact 5.0.x bodies and
passes against both the 5.0.0 code and 5.1.0.

What is new:

- **Inputs.** `kind` and `access_policies` on each connection, and `access_policy_api_version`
  (default `2016-06-01`, the api-version Microsoft's templates use for connections and their
  access policies alike).
- **Outputs.** `connection_runtime_urls`, `standard_managed_api_connections` and
  `access_policy_ids`. `api_connections` gains `kind` and `connection_runtime_url` on each object.
- **Validation.** `api_version` must now look like an api-version (`2016-06-01`, or a
  `-preview` one); any real api-version still passes.

The tests pass on azapi 2.14.0 and on 2.0.1, the oldest release the `>= 2.0.0` constraint can
select (2.0.0 itself was only published as a beta).

## Upgrading from 4.x

Version 5 of this module requires azurerm `>= 5.0.0, < 6.0.0`, following the estate's azurerm major.
The module uses azurerm only for `parse_resource_id`, which azurerm 5 did not change, and the
connections themselves are azapi resources, so the inputs are the same and a 4.x call works
unchanged. azurerm 5.16's `azurerm_api_connection` still has no managed identity auth or parameter
value sets, so the module stays on azapi.

azurerm 5 also registers no resource providers by default. The subscription needs `Microsoft.Web`
registered; list it in the azurerm provider's `resource_providers_to_register`, as the examples do.

## Examples

- [`examples/minimal`](./examples/minimal) - one managed identity connection.
- [`examples/complete`](./examples/complete) - all three auth shapes plus a full-id binding, with
  a real storage key wired through the sensitive variable, and a V2 connection whose access policy
  grants a user-assigned identity standing in for a Logic App Standard.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `api_connection_without_stored_credentials` | `azapi_resource` | Leave out `parameterValues`, and any secret in `parameterValueSet`, so that no key or password is kept in the connection or in state. Use a managed identity: `use_managed_identity` in the Libre DevOps module or, if the connector has several ways to sign in, a `parameter_value_set` for an identity, such as `managedIdentityAuth` for Blob Storage or `oauthMI` for Key Vault and SQL Server. Ignore this for a connector that works only with a key. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in a `.trivyignore.yaml` (the machine-applied source of
truth, passed to Trivy with `--ignorefile`) and are mirrored in a table here so the reason is
auditable.

There are currently **no exceptions**: the module and its examples scan clean.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
