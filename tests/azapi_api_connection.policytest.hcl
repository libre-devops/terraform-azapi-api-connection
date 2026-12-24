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

# A connection that somebody consents to in the portal.
resource "azapi_resource" "consent_in_the_portal" {
  attrs = {
    type = local.connection
    body = {
      properties = {
        displayName       = "example"
        parameterValueSet = { name = "oauthMI", values = {} }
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
