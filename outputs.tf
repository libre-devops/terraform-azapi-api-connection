output "api_connection_ids" {
  description = "Map of connection name to its id."
  value       = { for k, r in azapi_resource.this : k => r.id }
}

output "api_connection_ids_zipmap" {
  description = "Map of connection name to { name, id }, for easy composition with other modules (Logic App workflow parameters, for example)."
  value       = { for k, r in azapi_resource.this : k => { name = r.name, id = r.id } }
}

output "api_connections" {
  description = "Map of connection name to { id, name, display_name, managed_api_id, and the exported api metadata, statuses, and parameter value type }."
  value = {
    for k, r in azapi_resource.this : k => {
      id                   = r.id
      name                 = r.name
      display_name         = var.api_connections[k].display_name != null ? var.api_connections[k].display_name : k
      managed_api_id       = local.api_ids[k]
      api                  = try(r.output.properties.api, null)
      statuses             = try(r.output.properties.statuses, null)
      parameter_value_type = try(r.output.properties.parameterValueType, null)
    }
  }
}
