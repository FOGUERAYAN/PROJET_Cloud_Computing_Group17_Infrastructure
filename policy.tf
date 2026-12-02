# Gouvernance : les 3 tags obligatoires sont hérités du groupe de ressources.
# Effet "modify" : Azure ajoute le tag manquant au lieu de refuser la création
# (un deny bloquerait le disque système de la VM, créé sans tags par Azure).
locals {
  required_tags = ["owner", "project", "environment"]
}

resource "azurerm_resource_group_policy_assignment" "inherit_tags" {
  for_each             = toset(local.required_tags)
  name                 = "inherit-tag-${each.key}"
  display_name         = "Hériter du tag ${each.key} du groupe de ressources"
  resource_group_id    = azurerm_resource_group.main.id
  policy_definition_id = "/providers/Microsoft.Authorization/policyDefinitions/ea3f2387-9b95-492a-a190-fcdc54f7b070"
  location             = azurerm_resource_group.main.location

  parameters = jsonencode({
    tagName = { value = each.key }
  })

  # Un effet modify a besoin d'une identité pour écrire les tags
  identity {
    type = "SystemAssigned"
  }
}

# Droit de l'identité de la policy (rôle listé dans la définition), limité au groupe de ressources
resource "azurerm_role_assignment" "policy_tags" {
  for_each             = azurerm_resource_group_policy_assignment.inherit_tags
  scope                = azurerm_resource_group.main.id
  role_definition_name = "Contributor"
  principal_id         = each.value.identity[0].principal_id
}

# Rattrapage des ressources déjà existantes (sinon seules les nouvelles sont taguées)
resource "azurerm_resource_group_policy_remediation" "inherit_tags" {
  for_each             = azurerm_resource_group_policy_assignment.inherit_tags
  name                 = "remediate-${each.key}"
  resource_group_id    = azurerm_resource_group.main.id
  policy_assignment_id = each.value.id

  depends_on = [azurerm_role_assignment.policy_tags]
}



