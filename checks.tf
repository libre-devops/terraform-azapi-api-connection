# check blocks run after every plan and apply and warn (without blocking) on configuration that would
# quietly misbehave.

# A secret parameter_values entry for a connection that authenticates with a managed identity or a
# parameter value set is dead configuration: the module will not send it.
check "secrets_match_auth_shape" {
  assert {
    condition = alltrue([
      for name, c in var.api_connections :
      !contains(keys(var.parameter_values), name) || (!c.use_managed_identity && c.parameter_value_set == null)
    ])
    error_message = "One or more connections have a parameter_values entry but authenticate via managed identity or a parameter value set; the secret entry is ignored."
  }
}
