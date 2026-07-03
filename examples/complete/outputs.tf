output "api_connection_ids_zipmap" {
  description = "Map of connection name to { name, id }."
  value       = module.api_connection.api_connection_ids_zipmap
}

output "api_connections" {
  description = "Map of connection name to its curated object (id, api metadata, statuses, auth type)."
  value       = module.api_connection.api_connections
}
