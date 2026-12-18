locals {
  rg = provider::azurerm::parse_resource_id(var.resource_group_id)

  # Managed API ids are per subscription and region: /providers/Microsoft.Web/locations/<region>/
  # managedApis/<name>. A full managed_api_id wins (custom connectors).
  api_ids = {
    for name, c in var.api_connections : name => coalesce(
      c.managed_api_id,
      "/subscriptions/${local.rg.subscription_id}/providers/Microsoft.Web/locations/${var.location}/managedApis/${coalesce(c.managed_api_name, "-")}"
    )
  }

  # V2 access policies flattened to "connection/label". The keys come from the map keys alone,
  # so they are known at plan even when the principal is an identity created in the same apply.
  access_policies = merge([
    for name, c in var.api_connections : {
      for label, p in c.access_policies : "${name}/${label}" => {
        connection = name
        object_id  = p.object_id
        tenant_id  = p.tenant_id
      }
    }
  ]...)
}

# The tenant an access policy defaults to. Read only when there is at least one access policy, so a
# Consumption-only (V1) call reads nothing it did not read before.
data "azapi_client_config" "current" {
  count = length(local.access_policies) > 0 ? 1 : 0
}

# The credential half of a Logic App connector, driven through azapi because the native azurerm
# resource cannot express managed identity auth (parameterValueType Alternative) or partial
# parameter value sets (the oAuth consent flow).
resource "azapi_resource" "this" {
  for_each = var.api_connections

  type                      = "Microsoft.Web/connections@${var.api_version}"
  name                      = each.key
  parent_id                 = var.resource_group_id
  location                  = var.location
  tags                      = merge(var.tags, coalesce(each.value.tags, {}))
  schema_validation_enabled = var.schema_validation_enabled

  # V1 (the default) sends no kind, exactly as 5.0.x did, so existing Consumption connections plan
  # no change. V2 is the Logic App Standard connection: ARM gives it a connectionRuntimeUrl and it
  # takes access policies.
  body = merge(each.value.kind == "V2" ? { kind = "V2" } : {}, {
    properties = merge(
      {
        api         = { id = local.api_ids[each.key] }
        displayName = coalesce(each.value.display_name, each.key)
      },

      # Managed identity auth: no credentials stored, the consuming Logic App presents its identity.
      each.value.use_managed_identity ? { parameterValueType = "Alternative" } : {},

      # A named auth scheme with partial values: an oAuth connection is created unauthenticated and
      # consented once in the portal (values are ignored after create, so the consent sticks).
      each.value.parameter_value_set != null ? {
        parameterValueSet = {
          name   = each.value.parameter_value_set.name
          values = { for k, v in each.value.parameter_value_set.values : k => { value = v } }
        }
      } : {},

      # Secret parameter values, only for credential-style connections (never alongside managed
      # identity or a value set).
      !each.value.use_managed_identity && each.value.parameter_value_set == null && contains(keys(var.parameter_values), each.key) ? {
        parameterValues = var.parameter_values[each.key]
      } : {},

      each.value.custom_parameter_values != null ? { customParameterValues = each.value.custom_parameter_values } : {},
      each.value.non_secret_parameter_values != null ? { nonSecretParameterValues = each.value.non_secret_parameter_values } : {},
    )
  })

  # The V1 list is the 5.0.x list unchanged (a changed list would plan an update on every existing
  # connection); only V2 adds the runtime URL that connections.json needs.
  response_export_values = concat(
    ["properties.api", "properties.statuses", "properties.parameterValueType"],
    each.value.kind == "V2" ? ["properties.connectionRuntimeUrl"] : [],
  )

  lifecycle {
    # Parameter values are write-only on the service side (reads never return secrets) and the
    # portal consent flow rewrites the value set: tracking either would fight every refresh.
    ignore_changes = [
      body.properties.parameterValues,
      body.properties.parameterValueSet,
    ]
  }

  timeouts {
    create = "30m"
    update = "30m"
    delete = "15m"
  }
}

# The access policy that lets a Logic App Standard use a V2 connection: without one the app's calls
# through the connection are refused. Named by the principal's object id, as Microsoft's own
# templates do, so a new identity (an app recreated, say) is a new policy rather than an edit.
resource "azapi_resource" "access_policy" {
  for_each = local.access_policies

  type      = "Microsoft.Web/connections/accessPolicies@${var.access_policy_api_version}"
  name      = each.value.object_id
  parent_id = azapi_resource.this[each.value.connection].id
  location  = var.location

  # azapi ships no schema for accessPolicies, so validation could only refuse the type.
  schema_validation_enabled = false

  body = {
    properties = {
      principal = {
        type = "ActiveDirectory"
        identity = {
          objectId = each.value.object_id
          tenantId = coalesce(each.value.tenant_id, one(data.azapi_client_config.current[*].tenant_id))
        }
      }
    }
  }

  timeouts {
    create = "30m"
    update = "30m"
    delete = "15m"
  }
}
