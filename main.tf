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

  body = {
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
  }

  response_export_values = ["properties.api", "properties.statuses", "properties.parameterValueType"]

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
