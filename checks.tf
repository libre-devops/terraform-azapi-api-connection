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

# A V2 connection is usable by a Logic App Standard only through an access policy for the app's
# identity. One created here with none works only if the policy is granted elsewhere.
check "v2_connections_have_access_policies" {
  assert {
    condition     = alltrue([for c in values(var.api_connections) : c.kind != "V2" || length(c.access_policies) > 0])
    error_message = "One or more V2 connections have no access_policies. A Logic App Standard cannot use a V2 connection until an access policy grants its managed identity; add one here unless it is granted elsewhere."
  }
}
