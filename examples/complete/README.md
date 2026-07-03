<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Every feature of the module. A CSV file watchlist exercising the full attribute surface (display
name, ISO8601 retention, description, labels), an inline CSV with deliberately messy spacing that
the trim pipeline cleans on import, and a native-items watchlist, all wired through the sentinel
module's onboarding_id so the onboarding ordering is explicit. Run it with `just e2e complete`,
which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
# Every feature of the module: a managed identity connection (Sentinel, as a playbook uses), an
# oAuth connection created unauthenticated for portal consent (Office 365), a key-based connection
# fed a real storage account key through the sensitive parameter_values variable plus a non-secret
# account name, and a connection bound by full managed API id. Applied then destroyed in one CI run.
locals {
  location = lookup(var.regions, var.loc, "uksouth")
  rg_name  = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  sa_name  = "st${var.short}${var.loc}${terraform.workspace}apic02"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azurerm-api-connection" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 4.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

# A disposable storage account whose key feeds the azureblob connection below. Only the management
# plane is touched (the key lands in the connection, no data-plane access), so the module's
# deny-by-default network rules stay untouched.
module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 4.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  storage_accounts = {
    (local.sa_name) = {}
  }
}

module "api_connection" {
  source = "../../"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  api_connections = {
    # Managed identity: no credentials stored; the Logic App presents its identity. This is the
    # shape Sentinel playbooks should use.
    "azuresentinel-mi" = {
      managed_api_name     = "azuresentinel"
      display_name         = "Microsoft Sentinel (managed identity)"
      use_managed_identity = true
      tags                 = { Component = "sentinel" }
    }

    # oAuth: created unauthenticated with a named parameter value set; a human consents once in
    # the portal and the consent sticks (parameter values are ignored after create).
    "office365-oauth" = {
      managed_api_name = "office365"
      display_name     = "Office 365 (consent pending)"

      parameter_value_set = {
        name   = "oauthMI"
        values = {}
      }
    }

    # Key-based: the access key rides in via the sensitive parameter_values variable; the account
    # name is non-secret metadata.
    "azureblob-key" = {
      managed_api_name            = "azureblob"
      display_name                = "Blob storage (account key)"
      non_secret_parameter_values = { accountName = local.sa_name }
    }

    # A full managed API id used as-is (how custom connectors are bound).
    "keyvault-by-id" = {
      managed_api_id       = "/subscriptions/${split("/", module.rg.ids[local.rg_name])[2]}/providers/Microsoft.Web/locations/${local.location}/managedApis/keyvault"
      use_managed_identity = true
    }
  }

  parameter_values = {
    "azureblob-key" = {
      accountName = local.sa_name
      accessKey   = module.storage.primary_access_keys[local.sa_name]
    }
  }
}
```

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azapi"></a> [azapi](#requirement\_azapi) | >= 2.0.0, < 3.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 4.0.0, < 5.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_api_connection"></a> [api\_connection](#module\_api\_connection) | ../../ | n/a |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 4.0 |
| <a name="module_storage"></a> [storage](#module\_storage) | libre-devops/storage-account/azurerm | ~> 4.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_aws_cloudtrail_role_arn"></a> [aws\_cloudtrail\_role\_arn](#input\_aws\_cloudtrail\_role\_arn) | The AWS role ARN for the CloudTrail connector (external id must be the workspace id). | `string` | `"arn:aws:iam::123456789012:role/SentinelCloudTrail"` | no |
| <a name="input_aws_s3_role_arn"></a> [aws\_s3\_role\_arn](#input\_aws\_s3\_role\_arn) | The AWS role ARN for the S3 connector (OIDC\_ prefixed when using web identity). | `string` | `"arn:aws:iam::123456789012:role/OIDC_SentinelS3"` | no |
| <a name="input_aws_s3_sqs_urls"></a> [aws\_s3\_sqs\_urls](#input\_aws\_s3\_sqs\_urls) | The SQS queue URLs the S3 connector reads notifications from. | `list(string)` | <pre>[<br/>  "https://sqs.eu-west-1.amazonaws.com/123456789012/flowlogs"<br/>]</pre> | no |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_enable_external_connectors"></a> [enable\_external\_connectors](#input\_enable\_external\_connectors) | Create the AWS and TAXII connectors. Off by default: Azure validates the AWS role against a real AWS account and polls the TAXII server at create. | `bool` | `false` | no |
| <a name="input_enable_fusion_rule"></a> [enable\_fusion\_rule](#input\_enable\_fusion\_rule) | Manage the Fusion rule. Off by default: Sentinel pre-enables BuiltInFusion on every new workspace, so a net-new create conflicts (import it instead on real workspaces). | `bool` | `false` | no |
| <a name="input_enable_licensed_connectors"></a> [enable\_licensed\_connectors](#input\_enable\_licensed\_connectors) | Create the Defender for Endpoint and Defender XDR connectors. Off by default: they fail with 401 InvalidLicense on tenants without those licenses. | `bool` | `false` | no |
| <a name="input_enable_mlba_rule"></a> [enable\_mlba\_rule](#input\_enable\_mlba\_rule) | Create the MLBA rule. Off by default: MLBA templates only exist in workspaces already fed by the matching connector. | `bool` | `false` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_mlba_template_guid"></a> [mlba\_template\_guid](#input\_mlba\_template\_guid) | The MLBA alert rule template GUID to enable when enable\_mlba\_rule is true (read it from your workspace's alert rule templates). | `string` | `"fa118b98-de46-4e94-87f9-8e6d5060b60b"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |
| <a name="input_taxii_api_root_url"></a> [taxii\_api\_root\_url](#input\_taxii\_api\_root\_url) | The TAXII 2.x API root URL. | `string` | `"https://taxii.example.com/api/v21/"` | no |
| <a name="input_taxii_collection_id"></a> [taxii\_collection\_id](#input\_taxii\_collection\_id) | The TAXII collection id to poll. | `string` | `"0aba3e12-0000-4000-8000-000000000001"` | no |
| <a name="input_taxii_password"></a> [taxii\_password](#input\_taxii\_password) | The TAXII password (paired with the connector's user\_name). | `string` | `"change-me"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_api_connection_ids_zipmap"></a> [api\_connection\_ids\_zipmap](#output\_api\_connection\_ids\_zipmap) | Map of connection name to { name, id }. |
| <a name="output_api_connections"></a> [api\_connections](#output\_api\_connections) | Map of connection name to its curated object (id, api metadata, statuses, auth type). |
<!-- END_TF_DOCS -->
