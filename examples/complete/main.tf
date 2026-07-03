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
