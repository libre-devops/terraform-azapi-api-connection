output "access_policy_ids" {
  description = "Map of \"connection/label\" (the connection name and the access policy label) to the id of the V2 connection access policy created for it. Empty when no connection has access_policies."
  value       = { for k, r in azapi_resource.access_policy : k => r.id }
}

output "api_connection_ids" {
  description = "Map of connection name to its id."
  value       = { for k, r in azapi_resource.this : k => r.id }
}

output "api_connection_ids_zipmap" {
  description = "Map of connection name to { name, id }, for easy composition with other modules (Logic App workflow parameters, for example)."
  value       = { for k, r in azapi_resource.this : k => { name = r.name, id = r.id } }
}

output "api_connections" {
  description = "Map of connection name to { id, name, display_name, managed_api_id, kind, connection_runtime_url (V2 only, null for V1), and the exported api metadata, statuses, and parameter value type }."
  value = {
    for k, r in azapi_resource.this : k => {
      id                     = r.id
      name                   = r.name
      display_name           = var.api_connections[k].display_name != null ? var.api_connections[k].display_name : k
      managed_api_id         = local.api_ids[k]
      kind                   = var.api_connections[k].kind
      connection_runtime_url = var.api_connections[k].kind == "V2" ? try(r.output.properties.connectionRuntimeUrl, null) : null
      api                    = try(r.output.properties.api, null)
      statuses               = try(r.output.properties.statuses, null)
      parameter_value_type   = try(r.output.properties.parameterValueType, null)
    }
  }
}

output "connection_runtime_urls" {
  description = "Map of connection name to its runtime URL (properties.connectionRuntimeUrl), the endpoint a Logic App Standard's connections.json points at. Null for V1 connections, which have none."
  value       = { for k, r in azapi_resource.this : k => var.api_connections[k].kind == "V2" ? try(r.output.properties.connectionRuntimeUrl, null) : null }
}

output "standard_managed_api_connections" {
  description = "The V2 connections shaped exactly for the managed_api_connections input of libre-devops/logic-app-standard-workflows/azapi: map of connection name to { connection_id, managed_api_id, connection_runtime_url, managed_identity_auth }. The name becomes the referenceName the workflows use. managed_identity_auth is always true: it is the app's authentication to the connection (what the access policy grants), not the connection's authentication to its target. V1 connections are left out, and the output waits for the access policies."
  value = {
    for k, r in azapi_resource.this : k => {
      connection_id          = r.id
      managed_api_id         = local.api_ids[k]
      connection_runtime_url = try(r.output.properties.connectionRuntimeUrl, null)
      managed_identity_auth  = true
    } if var.api_connections[k].kind == "V2"
  }

  # Whatever consumes this (the workflows module's content deploy) waits for the access policies,
  # so the app is granted its connections before its workflows can call them.
  depends_on = [azapi_resource.access_policy]
}
