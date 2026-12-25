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
    # signs in another way: a managed identity, or consent in the portal. Values in sensitive_body are not
    # seen either, because Terraform never stores them and no policy can read them.
    credentials = core::try(core::keys(attrs.body.properties.parameterValues), [])
    # A connector with several ways to sign in takes its values in a set, and a set holds plain settings
    # too, such as vaultName or token:clientId. So only a name that ends like a secret counts: accessKey,
    # password, token:clientSecret, connectionString, apiToken. The name token alone is no secret. It
    # stands for a managed identity, or for consent in the portal.
    secrets = [
      for name in core::try(core::keys(attrs.body.properties.parameterValueSet.values), []) : name
      if core::length(core::regexall("(key|password|passphrase|secret|connectionstring|.token)$", core::lower(name))) > 0
    ]
  }

  enforce {
    condition     = core::alltrue([core::length(local.credentials) == 0, core::length(local.secrets) == 0])
    error_message = "Leave out parameterValues, and any secret in parameterValueSet, so that no key or password is kept in the connection or in state. Use a managed identity: use_managed_identity in the Libre DevOps module or, if the connector has several ways to sign in, a parameter_value_set for an identity, such as managedIdentityAuth for Blob Storage or oauthMI for Key Vault and SQL Server. Ignore this for a connector that works only with a key."
  }
}
