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
