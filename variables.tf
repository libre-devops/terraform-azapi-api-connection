variable "access_policy_api_version" {
  description = "The Microsoft.Web/connections/accessPolicies API version azapi drives for V2 connection access policies. azapi's embedded schema has no accessPolicies type, so these requests are never schema validated, whatever schema_validation_enabled says."
  type        = string
  default     = "2016-06-01"

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}(-preview)?$", var.access_policy_api_version))
    error_message = "access_policy_api_version must look like 2016-06-01."
  }
}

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

Connection kind, for the app that consumes the connection:
- `kind = "V1"` (default): a Logic App Consumption connection. The request body is exactly what
  5.0.x sent (no kind property), so existing connections plan no change.
- `kind = "V2"`: a Logic App Standard connection. ARM returns its connectionRuntimeUrl, which
  goes into the app's connections.json, and the app can use it only once an access policy grants
  the app's managed identity.

`access_policies` (V2 only) are the Microsoft.Web/connections/accessPolicies children, keyed by a
label of your choice: `object_id` is the principal (normally the Standard app's system-assigned
identity principal id), and `tenant_id` defaults to the tenant azapi authenticates to.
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

    kind = optional(string, "V1")
    access_policies = optional(map(object({
      object_id = string
      tenant_id = optional(string)
    })), {})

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

  validation {
    condition     = alltrue([for c in values(var.api_connections) : contains(["V1", "V2"], c.kind)])
    error_message = "Each connection kind must be V1 (Logic App Consumption, the default) or V2 (Logic App Standard)."
  }

  # Microsoft documents access policies for V2 connections (Logic App Standard) only; a Consumption
  # app reaches its V1 connection through the workflow's $connections parameter and needs none.
  # Catch the mix-up at plan rather than at the PUT.
  validation {
    condition     = alltrue([for c in values(var.api_connections) : c.kind == "V2" || length(c.access_policies) == 0])
    error_message = "access_policies are for V2 connections (Logic App Standard) only: set kind = \"V2\" on the connection, or drop its access_policies. A Logic App Consumption connection (V1) needs no access policy."
  }

  validation {
    condition = alltrue(flatten([
      for c in values(var.api_connections) : [
        for p in values(c.access_policies) :
        can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", p.object_id)) &&
        (p.tenant_id == null || can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", p.tenant_id)))
      ]
    ]))
    error_message = "Each access policy object_id (and tenant_id, when set) must be a GUID: the principal's object id, such as a Logic App Standard system-assigned identity principal id."
  }
}

variable "api_version" {
  description = "The Microsoft.Web/connections API version azapi drives."
  type        = string
  default     = "2016-06-01"

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}(-preview)?$", var.api_version))
    error_message = "api_version must look like 2016-06-01."
  }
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
  description = "Whether azapi validates the connection request body against its embedded ARM schema before sending it. Off by default: the embedded 2016-06-01 connections schema does not model parameterValueType (managed identity), parameterValueSet (oAuth) or the V2 kind even though ARM accepts all three. Access policies are never schema validated (azapi has no schema for them)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to every connection (merged with any per-connection tags)."
  type        = map(string)
  default     = {}
}
