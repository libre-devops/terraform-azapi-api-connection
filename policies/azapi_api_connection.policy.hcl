# Keeps keys and passwords out of Logic App connections. In an HCP Terraform or Terraform Enterprise
# policy set this checks every Microsoft.Web/connections written with azapi_resource, whichever module
# or resource block it comes from.
policy {
  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = ">= 2.0.0, < 3.0.0"
    }
  }
}

resource_policy "azapi_resource" "api_connection_without_stored_credentials" {
  enforcement_level = "advisory"

  # Azure compares resource types without case.
  filter = core::startswith(core::lower(attrs.type), "microsoft.web/connections@")

  locals {
    # Only the names, because a plan may not know every value yet. There are none when the connection
    # signs in another way: a managed identity, or consent in the portal.
    credentials = core::try(core::keys(attrs.body.properties.parameterValues), [])
  }

  enforce {
    condition     = core::length(local.credentials) == 0
    error_message = "Leave out parameterValues and let the connection use a managed identity (use_managed_identity in the Libre DevOps module, or a parameter_value_set named managedIdentityAuth if the connector has several ways to sign in), so that no key is kept in the connection or in state. Ignore this for a connector that works only with a key."
  }
}
