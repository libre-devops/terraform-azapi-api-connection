policytest {
  targets = ["azapi_api_connection.policy.hcl"]
}

locals {
  connection = "Microsoft.Web/connections@2016-06-01"
}

# What the module builds when only the required inputs are given.
resource "azapi_resource" "module_defaults" {
  attrs = {
    type = local.connection
    body = { properties = { displayName = "example" } }
  }
}

resource "azapi_resource" "managed_identity" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName        = "example"
        parameterValueType = "Alternative"
      }
    }
  }
}

# A managed identity on a connector with several ways to sign in.
resource "azapi_resource" "managed_identity_value_set" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "managedIdentityAuth", values = {} }
      }
    }
  }
}

resource "azapi_resource" "managed_identity_on_key_vault" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "oauthMI", values = { vaultName = { value = "example" } } }
      }
    }
  }
}

# A connection that somebody consents to in the portal.
resource "azapi_resource" "consent_in_the_portal" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "oauthDefault", values = {} }
      }
    }
  }
}

# Values that are not secret have a property of their own.
resource "azapi_resource" "values_that_are_not_secret" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName              = "example"
        nonSecretParameterValues = { accountName = "example" }
        parameterValues          = {}
      }
    }
  }
}

# Names that sound like a secret, but hold none.
resource "azapi_resource" "plain_names_in_a_value_set" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName = "example"
        parameterValueSet = {
          name = "example"
          values = {
            keyVaultName     = { value = "example" }
            token            = { value = "example" }
            "token:clientId" = { value = "00000000-0000-0000-0000-000000000000" }
            tokenAudience    = { value = "https://management.azure.com" }
          }
        }
      }
    }
  }
}

resource "azapi_resource" "storage_key" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName     = "example"
        parameterValues = { accountName = "example", accessKey = "example" }
      }
    }
  }
}

# Connectors with several ways to sign in take the secret in a value set.
resource "azapi_resource" "key_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "keyBasedAuth", values = { accountName = { value = "example" }, accessKey = { value = "example" } } }
      }
    }
  }
}

resource "azapi_resource" "client_secret_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName = "example"
        parameterValueSet = {
          name = "oauthServicePrincipal"
          values = {
            vaultName            = { value = "example" }
            "token:TenantId"     = { value = "00000000-0000-0000-0000-000000000000" }
            "token:clientId"     = { value = "00000000-0000-0000-0000-000000000000" }
            "token:clientSecret" = { value = "example" }
          }
        }
      }
    }
  }
}

resource "azapi_resource" "connection_string_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "connectionstringauth", values = { connectionString = { value = "example" } } }
      }
    }
  }
}

resource "azapi_resource" "password_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName = "example"
        parameterValueSet = {
          name = "sqlAuthentication"
          values = {
            server   = { value = "sql.example.com" }
            database = { value = "example" }
            username = { value = "example" }
            password = { value = "example" }
          }
        }
      }
    }
  }
}

resource "azapi_resource" "api_token_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "APIToken", values = { username = { value = "example" }, apiToken = { value = "example" } } }
      }
    }
  }
}

resource "azapi_resource" "passphrase_in_a_value_set" {
  expect_failure = true
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "example", values = { hostName = { value = "sftp.example.com" }, passphrase = { value = "example" } } }
      }
    }
  }
}

# Azure takes the type in any case, and so does the policy.
resource "azapi_resource" "type_in_lower_case" {
  expect_failure = true
  attrs = {
    type = "microsoft.web/connections@2016-06-01"
    body = { properties = { parameterValues = { accessKey = "example" } } }
  }
}

# Other azapi resources are left alone.
resource "azapi_resource" "something_else" {
  attrs = {
    type = "Microsoft.Web/connectionGateways@2016-06-01"
    body = { properties = { parameterValues = { accessKey = "example" } } }
  }
}
