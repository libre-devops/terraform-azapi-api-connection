# Logic App Standard (V2) connections and their access policies. azapi is mocked (no credentials, no
# cloud). The mocks:
#   - the client config the default tenant comes from returns a fixed tenant;
#   - ids are connection-shaped, because azapi validates an access policy's parent_id even when
#     mocked;
#   - every response carries a connectionRuntimeUrl, V1 included, so the tests also prove the
#     outputs report a runtime URL for V2 connections only.
#   terraform init -backend=false && terraform test

mock_provider "azapi" {
  mock_resource "azapi_resource" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001/providers/Microsoft.Web/connections/mocked"
      output = {
        properties = {
          connectionRuntimeUrl = "https://0123456789abcdef.00.common.logic-uksouth.azure-apihub.net/apim/azuresentinel/0123456789abcdef/"
        }
      }
    }
  }

  mock_data "azapi_client_config" {
    defaults = {
      tenant_id       = "11111111-1111-1111-1111-111111111111"
      subscription_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

mock_provider "azurerm" {}

variables {
  resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-ldo-uks-tst-001"
  location          = "uksouth"
}

# A V2 managed identity connection with an access policy on the client tenant, a V2 multi-auth
# connection with an explicit tenant, and a V1 connection beside them.
run "v2_body_and_access_policies" {
  command = apply

  variables {
    api_connections = {
      "sentinel-std" = {
        managed_api_name     = "azuresentinel"
        kind                 = "V2"
        use_managed_identity = true

        access_policies = {
          "logic-app-01" = { object_id = "22222222-2222-2222-2222-222222222222" }
        }
      }

      "keyvault-std" = {
        managed_api_name    = "keyvault"
        kind                = "V2"
        parameter_value_set = { name = "oauthMI", values = { vaultName = "kv-ldo-uks-tst-001" } }

        access_policies = {
          "logic-app-01" = { object_id = "22222222-2222-2222-2222-222222222222" }
          "logic-app-02" = {
            object_id = "33333333-3333-3333-3333-333333333333"
            tenant_id = "44444444-4444-4444-4444-444444444444"
          }
        }
      }

      "sentinel-consumption" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
      }
    }
  }

  assert {
    condition = jsonencode(azapi_resource.this["sentinel-std"].body) == jsonencode({
      kind = "V2"
      properties = {
        api                = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/azuresentinel" }
        displayName        = "sentinel-std"
        parameterValueType = "Alternative"
      }
    })
    error_message = "A V2 connection body should be the V1 body plus kind V2."
  }

  assert {
    condition     = azapi_resource.this["keyvault-std"].body.kind == "V2" && azapi_resource.this["keyvault-std"].body.properties.parameterValueSet.values.vaultName.value == "kv-ldo-uks-tst-001"
    error_message = "A V2 connection should carry kind V2 alongside its parameter value set."
  }

  assert {
    condition     = !can(azapi_resource.this["sentinel-consumption"].body.kind)
    error_message = "A V1 connection must not send kind."
  }

  assert {
    condition     = jsonencode(azapi_resource.this["sentinel-std"].response_export_values) == jsonencode(["properties.api", "properties.statuses", "properties.parameterValueType", "properties.connectionRuntimeUrl"])
    error_message = "A V2 connection should also export properties.connectionRuntimeUrl."
  }

  assert {
    condition     = length(azapi_resource.access_policy) == 3
    error_message = "Three access policies should be created (one on sentinel-std, two on keyvault-std)."
  }

  assert {
    condition     = azapi_resource.access_policy["sentinel-std/logic-app-01"].type == "Microsoft.Web/connections/accessPolicies@2016-06-01"
    error_message = "The access policy should use the accessPolicies type at the default api-version."
  }

  assert {
    condition     = azapi_resource.access_policy["sentinel-std/logic-app-01"].name == "22222222-2222-2222-2222-222222222222"
    error_message = "The access policy should be named by the principal's object id."
  }

  assert {
    condition     = azapi_resource.access_policy["sentinel-std/logic-app-01"].parent_id == azapi_resource.this["sentinel-std"].id
    error_message = "The access policy should be a child of its connection."
  }

  assert {
    condition     = azapi_resource.access_policy["sentinel-std/logic-app-01"].location == "uksouth" && azapi_resource.access_policy["sentinel-std/logic-app-01"].schema_validation_enabled == false
    error_message = "The access policy should carry the location and skip schema validation."
  }

  assert {
    condition = jsonencode(azapi_resource.access_policy["sentinel-std/logic-app-01"].body) == jsonencode({
      properties = {
        principal = {
          type = "ActiveDirectory"
          identity = {
            objectId = "22222222-2222-2222-2222-222222222222"
            tenantId = "11111111-1111-1111-1111-111111111111"
          }
        }
      }
    })
    error_message = "The access policy body should be an ActiveDirectory principal on the client tenant by default."
  }

  assert {
    condition     = azapi_resource.access_policy["keyvault-std/logic-app-02"].body.properties.principal.identity.tenantId == "44444444-4444-4444-4444-444444444444"
    error_message = "An explicit tenant_id should win over the client tenant."
  }

  assert {
    condition     = azapi_resource.access_policy["keyvault-std/logic-app-02"].parent_id == azapi_resource.this["keyvault-std"].id
    error_message = "Each access policy should hang off its own connection."
  }
}

# The outputs, with the runtime URL ARM would return. A V1 connection in the same call stays out of
# the Standard map and reports no runtime URL, even though the mocked response carries one.
run "v2_outputs" {
  command = apply

  variables {
    api_connections = {
      "sentinel-std" = {
        managed_api_name     = "azuresentinel"
        kind                 = "V2"
        use_managed_identity = true
        access_policies      = { "logic-app-01" = { object_id = "22222222-2222-2222-2222-222222222222" } }
      }

      "sentinel-consumption" = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
      }
    }
  }

  assert {
    condition     = output.connection_runtime_urls["sentinel-std"] == "https://0123456789abcdef.00.common.logic-uksouth.azure-apihub.net/apim/azuresentinel/0123456789abcdef/"
    error_message = "connection_runtime_urls should carry the V2 runtime URL."
  }

  assert {
    condition     = output.connection_runtime_urls["sentinel-consumption"] == null
    error_message = "connection_runtime_urls should be null for a V1 connection."
  }

  assert {
    condition     = output.api_connections["sentinel-std"].kind == "V2" && output.api_connections["sentinel-std"].connection_runtime_url == output.connection_runtime_urls["sentinel-std"]
    error_message = "api_connections should report the kind and runtime URL."
  }

  assert {
    condition     = output.api_connections["sentinel-consumption"].kind == "V1" && output.api_connections["sentinel-consumption"].connection_runtime_url == null
    error_message = "api_connections should report V1 and no runtime URL for a Consumption connection."
  }

  assert {
    condition = output.standard_managed_api_connections == {
      "sentinel-std" = {
        connection_id          = azapi_resource.this["sentinel-std"].id
        managed_api_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Web/locations/uksouth/managedApis/azuresentinel"
        connection_runtime_url = "https://0123456789abcdef.00.common.logic-uksouth.azure-apihub.net/apim/azuresentinel/0123456789abcdef/"
        managed_identity_auth  = true
      }
    }
    error_message = "standard_managed_api_connections should hold only the V2 connection, in the workflows module's managed_api_connections shape."
  }

  assert {
    condition     = keys(output.access_policy_ids) == ["sentinel-std/logic-app-01"] && output.access_policy_ids["sentinel-std/logic-app-01"] == azapi_resource.access_policy["sentinel-std/logic-app-01"].id
    error_message = "access_policy_ids should be keyed connection/label."
  }
}

# An access policy on a V1 (Consumption) connection is rejected at plan.
run "rejects_access_policies_on_v1" {
  command = plan

  variables {
    api_connections = {
      bad = {
        managed_api_name     = "azuresentinel"
        use_managed_identity = true
        access_policies      = { "logic-app-01" = { object_id = "22222222-2222-2222-2222-222222222222" } }
      }
    }
  }

  expect_failures = [var.api_connections]
}

# Only V1 and V2 are connection kinds.
run "rejects_unknown_kind" {
  command = plan

  variables {
    api_connections = {
      bad = {
        managed_api_name = "azuresentinel"
        kind             = "V3"
      }
    }
  }

  expect_failures = [var.api_connections]
}

# An access policy principal must be an object id, not a name or a resource id.
run "rejects_non_guid_object_id" {
  command = plan

  variables {
    api_connections = {
      bad = {
        managed_api_name = "azuresentinel"
        kind             = "V2"
        access_policies  = { "logic-app-01" = { object_id = "logic-ldo-uks-tst-01" } }
      }
    }
  }

  expect_failures = [var.api_connections]
}

# A V2 connection with no access policy plans, but the check warns that no app can use it yet.
run "flags_v2_without_access_policy" {
  command = plan

  variables {
    api_connections = {
      "sentinel-std" = {
        managed_api_name     = "azuresentinel"
        kind                 = "V2"
        use_managed_identity = true
      }
    }
  }

  expect_failures = [check.v2_connections_have_access_policies]
}

# api-versions are validated.
run "rejects_bad_api_versions" {
  command = plan

  variables {
    api_version               = "latest"
    access_policy_api_version = "2016-06"
  }

  expect_failures = [var.api_version, var.access_policy_api_version]
}
