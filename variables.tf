variable "api_connections" {
  description = <<DESC
API connections (Microsoft.Web/connections, the credential half of a Logic App connector) keyed by
name; the key doubles as the display name unless display_name is set.

The API to bind is `managed_api_name` (the short connector name: azuresentinel, office365,
keyvault, azureblob, ...), resolved against the subscription and location, or a full
`managed_api_id` for custom connectors.

Authentication, one of three shapes:
- `use_managed_identity = true`: the connection authenticates with a managed identity
  (parameterValueType Alternative), no credentials stored.
- `parameter_value_set`: named auth scheme with partial values (an oAuth connection is created
  unauthenticated and consented once in the portal; the consent survives Terraform runs because
  parameter values are ignored after create).
- secret `parameter_values` (via the separate sensitive variable) and/or inline
  `non_secret_parameter_values` / `custom_parameter_values` for key- and token-style connectors.

Parameter values, timestamps, and Azure-managed API metadata are ignored after create, so portal
consent flows and service-side updates never fight Terraform.
DESC

  type = map(object({
    managed_api_name = optional(string)
    managed_api_id   = optional(string)

    display_name         = optional(string)
    use_managed_identity = optional(bool, false)

    parameter_value_set = optional(object({
      name   = string
      values = optional(map(string), {})
    }))

    non_secret_parameter_values = optional(map(string))
    custom_parameter_values     = optional(map(string))

    tags = optional(map(string))
  }))
  default = {}

  validation {
    condition     = alltrue([for c in values(var.api_connections) : (c.managed_api_name != null) != (c.managed_api_id != null)])
    error_message = "Each connection needs exactly one of managed_api_name (resolved against the subscription and location) or managed_api_id (full id)."
  }

  validation {
    condition     = alltrue([for c in values(var.api_connections) : !(c.use_managed_identity && c.parameter_value_set != null)])
    error_message = "use_managed_identity and parameter_value_set are mutually exclusive auth shapes."
  }

  validation {
    condition     = alltrue([for name in keys(var.api_connections) : can(regex("^[0-9a-zA-Z][0-9a-zA-Z-_.]{0,79}$", name))])
    error_message = "Each connection name (map key) must be 1 to 80 characters, alphanumeric with dashes, underscores, and dots, starting alphanumeric."
  }
}

variable "api_version" {
  description = "The Microsoft.Web/connections API version azapi drives."
  type        = string
  default     = "2016-06-01"
}

variable "location" {
  description = "The Azure region the connections (and the managed APIs they bind to) live in."
  type        = string
  nullable    = false
}

variable "parameter_values" {
  description = "Secret parameter values (connection strings, keys, tokens) keyed by the same connection name used in api_connections. Kept out of the main map so the connection definitions stay non-sensitive; ignored after create, so rotation happens by replacing the connection or updating out-of-band."
  type        = map(map(string))
  default     = {}
  sensitive   = true
}

variable "resource_group_id" {
  description = "The id of the resource group the API connections land in. Parsed for the subscription (to resolve managed API names) and the resource group name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("(?i)^/subscriptions/[^/]+/resourceGroups/[^/]+$", var.resource_group_id))
    error_message = "resource_group_id must be a resource group id (/subscriptions/<sub>/resourceGroups/<name>)."
  }
}

variable "schema_validation_enabled" {
  description = "Whether azapi validates the request body against its embedded ARM schema before sending it. Off by default: the embedded 2016-06-01 connections schema does not model parameterValueType (managed identity) or parameterValueSet (oAuth) even though ARM accepts both."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to every connection (merged with any per-connection tags)."
  type        = map(string)
  default     = {}
}
