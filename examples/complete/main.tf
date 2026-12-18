# Every feature of the module: a managed identity connection (Sentinel, as a playbook uses), an
# oAuth connection created unauthenticated for portal consent (Office 365), a key-based connection
# fed a real storage account key through the sensitive parameter_values variable plus a non-secret
# account name, a connection bound by full managed API id, and a Logic App Standard (V2) connection
# with its access policy. Applied then destroyed in one CI run.
locals {
  location = lookup(var.regions, var.loc, "uksouth")
  rg_name  = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  sa_name  = "st${var.short}${var.loc}${terraform.workspace}apic02"
  id_name  = "id-${var.short}-apic-${var.loc}-${terraform.workspace}-002"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azapi-api-connection" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

# A disposable storage account whose key feeds the azureblob connection below. Only the management
# plane is touched (the key lands in the connection, no data-plane access), so the module's
# deny-by-default network rules stay untouched.
module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  storage_accounts = {
    (local.sa_name) = {}
  }
}

# A user-assigned identity standing in for a Logic App Standard's identity: the V2 connection's
# access policy grants it, so the example exercises the access policy without the cost of a
# Workflow Standard plan. With a real app, grant its identity_principal_ids output instead.
module "identity" {
  source  = "libre-devops/user-assigned-managed-identity/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  user_assigned_identities = {
    (local.id_name) = {}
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

    # Logic App Standard: a V2 connection, which returns a connectionRuntimeUrl and is usable only
    # by the identities its access policies grant. The tenant defaults to azapi's own.
    "azuresentinel-std" = {
      managed_api_name     = "azuresentinel"
      display_name         = "Microsoft Sentinel (Logic App Standard)"
      kind                 = "V2"
      use_managed_identity = true

      access_policies = {
        "logic-app" = { object_id = module.identity.principal_ids[local.id_name] }
      }
    }
  }

  parameter_values = {
    "azureblob-key" = {
      accountName = local.sa_name
      accessKey   = module.storage.primary_access_keys[local.sa_name]
    }
  }
}
