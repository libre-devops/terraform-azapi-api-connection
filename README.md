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

Logic App API connections (Microsoft.Web/connections) with managed identity and oAuth done right,
via azapi.

[![CI](https://github.com/libre-devops/terraform-azapi-api-connection/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azapi-api-connection/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azapi-api-connection?sort=semver&label=release)](https://github.com/libre-devops/terraform-azapi-api-connection/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azapi-api-connection)](./LICENSE)

---

## Overview

API connections are the credential half of every Logic App connector, and the reason playbook
deployments fight Terraform: the native `azurerm_api_connection` resource cannot express managed
identity auth or the oAuth consent flow, and naive management makes every portal consent a diff.
This module drives the resource through azapi instead:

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
  a real storage key wired through the sensitive variable.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, and `just docs` (the
plan/apply/destroy recipes mirror the action, including the storage firewall dance; `just e2e`
applies an example then always destroys it, defaulting to `minimal`, so nothing is left running).
Releasing is also `just`:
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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.0.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azapi"></a> [azapi](#provider\_azapi) | >= 2.0.0, < 3.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azapi_resource.this](https://registry.terraform.io/providers/Azure/azapi/latest/docs/resources/resource) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_connections"></a> [api\_connections](#input\_api\_connections) | API connections (Microsoft.Web/connections, the credential half of a Logic App connector) keyed by<br/>name; the key doubles as the display name unless display\_name is set.<br/><br/>The API to bind is `managed_api_name` (the short connector name: azuresentinel, office365,<br/>keyvault, azureblob, ...), resolved against the subscription and location, or a full<br/>`managed_api_id` for custom connectors.<br/><br/>Authentication, one of three shapes:<br/>- `use_managed_identity = true`: the connection authenticates with a managed identity<br/>  (parameterValueType Alternative), no credentials stored.<br/>- `parameter_value_set`: named auth scheme with partial values (an oAuth connection is created<br/>  unauthenticated and consented once in the portal; the consent survives Terraform runs because<br/>  parameter values are ignored after create).<br/>- secret `parameter_values` (via the separate sensitive variable) and/or inline<br/>  `non_secret_parameter_values` / `custom_parameter_values` for key- and token-style connectors.<br/><br/>Parameter values, timestamps, and Azure-managed API metadata are ignored after create, so portal<br/>consent flows and service-side updates never fight Terraform. | <pre>map(object({<br/>    managed_api_name = optional(string)<br/>    managed_api_id   = optional(string)<br/><br/>    display_name         = optional(string)<br/>    use_managed_identity = optional(bool, false)<br/><br/>    parameter_value_set = optional(object({<br/>      name   = string<br/>      values = optional(map(string), {})<br/>    }))<br/><br/>    non_secret_parameter_values = optional(map(string))<br/>    custom_parameter_values     = optional(map(string))<br/><br/>    tags = optional(map(string))<br/>  }))</pre> | `{}` | no |
| <a name="input_api_version"></a> [api\_version](#input\_api\_version) | The Microsoft.Web/connections API version azapi drives. | `string` | `"2016-06-01"` | no |
| <a name="input_location"></a> [location](#input\_location) | The Azure region the connections (and the managed APIs they bind to) live in. | `string` | n/a | yes |
| <a name="input_parameter_values"></a> [parameter\_values](#input\_parameter\_values) | Secret parameter values (connection strings, keys, tokens) keyed by the same connection name used in api\_connections. Kept out of the main map so the connection definitions stay non-sensitive; ignored after create, so rotation happens by replacing the connection or updating out-of-band. | `map(map(string))` | `{}` | no |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | The id of the resource group the API connections land in. Parsed for the subscription (to resolve managed API names) and the resource group name. | `string` | n/a | yes |
| <a name="input_schema_validation_enabled"></a> [schema\_validation\_enabled](#input\_schema\_validation\_enabled) | Whether azapi validates the request body against its embedded ARM schema before sending it. Off by default: the embedded 2016-06-01 connections schema does not model parameterValueType (managed identity) or parameterValueSet (oAuth) even though ARM accepts both. | `bool` | `false` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to every connection (merged with any per-connection tags). | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_api_connection_ids"></a> [api\_connection\_ids](#output\_api\_connection\_ids) | Map of connection name to its id. |
| <a name="output_api_connection_ids_zipmap"></a> [api\_connection\_ids\_zipmap](#output\_api\_connection\_ids\_zipmap) | Map of connection name to { name, id }, for easy composition with other modules (Logic App workflow parameters, for example). |
| <a name="output_api_connections"></a> [api\_connections](#output\_api\_connections) | Map of connection name to { id, name, display\_name, managed\_api\_id, and the exported api metadata, statuses, and parameter value type }. |
<!-- END_TF_DOCS -->
