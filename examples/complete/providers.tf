provider "azurerm" {
  features {}

  storage_use_azuread = true
  use_oidc            = true

  # azurerm 5 registers no resource providers by default: list the ones this example uses.
  resource_providers_to_register = [
    "Microsoft.ManagedIdentity",
    "Microsoft.Storage",
    "Microsoft.Web",
  ]
}

# azapi drives the Microsoft.Web/connections resources; it authenticates exactly like azurerm
# (OIDC in CI, az CLI locally).
provider "azapi" {
  use_oidc = true
}
