# Tests for the module. azapi is mocked (no credentials, no cloud); azurerm is only used for its
# parse_resource_id provider function, which runs client-side:
#   terraform init -backend=false && terraform test

mock_provider "azapi" {}
mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
  tags              = { Environment = "tst" }
}

# The three auth shapes side by side: managed identity, an oAuth parameter value set, and secret
# parameter values, plus custom and non-secret values and the display name default.
run "all_auth_shapes" {
  command = apply

  variables {
    api_connections = {
      "sentinel-mi" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
        tags                 = { Component = "sentinel" }
      }

      "office365-oauth" = {
        managed_api_name = "office365"
        display_name     = "Office 365 (consent in portal)"

        parameter_value_set = {
          name   = "oauthMI"
          values = {}
        }
      }

      "storage-key" = {
        managed_api_name            = "azureblob"
        non_secret_parameter_values = { accountName = "stldoukstst001" }
      }

      "custom-connector" = {
        managed_api_id          = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Web/customApis/my-connector"
        custom_parameter_values = { environment = "tst" }
      }
    }

    parameter_values = {
      "storage-key" = { accessKey = "base64secret==" }
    }
  }

  assert {
    condition     = azapi_resource.this["sentinel-mi"].body.properties.parameterValueType == "Alternative"
    error_message = "Managed identity auth should set parameterValueType Alternative."
  }

  assert {
    condition     = azapi_resource.this["sentinel-mi"].body.properties.api.id == "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/azuresentinel"
    error_message = "managed_api_name should resolve against the subscription and location."
  }

  assert {
    condition     = azapi_resource.this["office365-oauth"].body.properties.parameterValueSet.name == "oauthMI"
    error_message = "The parameter value set should pass through by name."
  }

  assert {
    condition     = azapi_resource.this["office365-oauth"].body.properties.displayName == "Office 365 (consent in portal)"
    error_message = "An explicit display_name should win."
  }

  assert {
    condition     = azapi_resource.this["storage-key"].body.properties.parameterValues.accessKey == "base64secret=="
    error_message = "Secret parameter values should ride in from the sensitive variable."
  }

  assert {
    condition     = azapi_resource.this["storage-key"].body.properties.displayName == "storage-key"
    error_message = "display_name should default to the map key."
  }

  assert {
    condition     = azapi_resource.this["custom-connector"].body.properties.api.id == "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Web/customApis/my-connector"
    error_message = "A full managed_api_id should be used as-is."
  }

  assert {
    condition     = azapi_resource.this["sentinel-mi"].tags["Component"] == "sentinel" && azapi_resource.this["sentinel-mi"].tags["Environment"] == "tst"
    error_message = "Module tags and per-connection tags should merge."
  }
}

# A managed identity connection never carries parameterValues, even when a secret entry exists;
# the check flags the dead entry.
run "flags_dead_secret_entry" {
  command = apply

  variables {
    api_connections = {
      "sentinel-mi" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
      }
    }

    parameter_values = {
      "sentinel-mi" = { key = "should-not-be-sent" }
    }
  }

  expect_failures = [check.secrets_match_auth_shape]

  assert {
    condition     = !can(azapi_resource.this["sentinel-mi"].body.properties.parameterValues)
    error_message = "A managed identity connection must not carry parameterValues."
  }
}

# Both managed_api_name and managed_api_id (or neither) is rejected.
run "rejects_ambiguous_api" {
  command = plan

  variables {
    api_connections = {
      bad = {
        managed_api_name = "office365"
        managed_api_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/office365"
      }
    }
  }

  expect_failures = [var.api_connections]
}

# Managed identity plus a parameter value set is rejected.
run "rejects_conflicting_auth" {
  command = plan

  variables {
    api_connections = {
      bad = {
        managed_api_name     = "office365"
        use_managed_identity = true
        parameter_value_set  = { name = "oauthMI" }
      }
    }
  }

  expect_failures = [var.api_connections]
}

# A resource_group_id that is not a resource group id is rejected.
run "rejects_wrong_rg_id" {
  command = plan

  variables {
    resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-x/providers/Microsoft.KeyVault/vaults/kv-x"
  }

  expect_failures = [var.resource_group_id]
}

# The 5.0.x request, byte for byte. Every existing caller is V1 (the default), so the body and the
# exported response fields must be exactly what 5.0.x sent, or every existing connection would plan
# an update. The same assertions pass against the 5.0.0 code.
run "v1_body_unchanged" {
  command = apply

  variables {
    api_connections = {
      "sentinel-mi" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
      }

      "office365-oauth" = {
        managed_api_name    = "office365"
        parameter_value_set = { name = "oauthMI", values = { tenant = "contoso" } }
      }

      "storage-key" = {
        managed_api_name            = "azureblob"
        non_secret_parameter_values = { accountName = "stldoukstst001" }
        custom_parameter_values     = { environment = "tst" }
      }
    }

    parameter_values = {
      "storage-key" = { accessKey = "base64secret==" }
    }
  }

  assert {
    condition = jsonencode(azapi_resource.this["sentinel-mi"].body) == jsonencode({
      properties = {
        api                = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/azuresentinel" }
        displayName        = "sentinel-mi"
        parameterValueType = "Alternative"
      }
    })
    error_message = "A V1 managed identity connection body must be exactly the 5.0.x body (no kind)."
  }

  assert {
    condition = jsonencode(azapi_resource.this["office365-oauth"].body) == jsonencode({
      properties = {
        api               = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/office365" }
        displayName       = "office365-oauth"
        parameterValueSet = { name = "oauthMI", values = { tenant = { value = "contoso" } } }
      }
    })
    error_message = "A V1 parameter value set connection body must be exactly the 5.0.x body (no kind)."
  }

  assert {
    condition = jsonencode(azapi_resource.this["storage-key"].body) == jsonencode({
      properties = {
        api                      = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/azureblob" }
        displayName              = "storage-key"
        parameterValues          = { accessKey = "base64secret==" }
        customParameterValues    = { environment = "tst" }
        nonSecretParameterValues = { accountName = "stldoukstst001" }
      }
    })
    error_message = "A V1 key-based connection body must be exactly the 5.0.x body (no kind)."
  }

  assert {
    condition = alltrue([
      for r in values(azapi_resource.this) :
      jsonencode(r.response_export_values) == jsonencode(["properties.api", "properties.statuses", "properties.parameterValueType"])
    ])
    error_message = "V1 connections must export exactly the 5.0.x response fields."
  }
}

# The outputs a V1-only caller sees: the new fields are there and empty, and nothing else is created.
run "v1_outputs" {
  command = apply

  variables {
    api_connections = {
      "sentinel-mi" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
      }
    }
  }

  assert {
    condition     = output.api_connections["sentinel-mi"].kind == "V1" && output.api_connections["sentinel-mi"].connection_runtime_url == null
    error_message = "A V1 connection should report kind V1 and no runtime URL."
  }

  assert {
    condition     = output.connection_runtime_urls == { "sentinel-mi" = null }
    error_message = "connection_runtime_urls should map a V1 connection to null."
  }

  assert {
    condition     = length(output.standard_managed_api_connections) == 0 && length(output.access_policy_ids) == 0
    error_message = "A V1-only call should produce no Standard connections and no access policies."
  }

  assert {
    condition     = length(azapi_resource.access_policy) == 0 && length(data.azapi_client_config.current) == 0
    error_message = "A V1-only call must create no access policy and read no client config."
  }
}
