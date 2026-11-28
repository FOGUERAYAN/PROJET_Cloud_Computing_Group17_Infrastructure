output "app_identity_id" {
  description = "ID de l'identité managée (à attacher à la VM)"
  value       = azurerm_user_assigned_identity.app.id
}

output "app_identity_principal_id" {
  description = "principal_id (pour le module storage : rôles RBAC)"
  value       = azurerm_user_assigned_identity.app.principal_id
}

output "app_identity_client_id" {
  description = "client_id (variable AZURE_CLIENT_ID de l'app)"
  value       = azurerm_user_assigned_identity.app.client_id
}

output "acr_id" {
  value = azurerm_container_registry.this.id
}

output "acr_name" {
  description = "Nom de l'ACR sans .azurecr.io (variable GitHub ACR_NAME)"
  value       = azurerm_container_registry.this.name
}

output "acr_login_server" {
  value = azurerm_container_registry.this.login_server
}

output "key_vault_id" {
  value = azurerm_key_vault.this.id
}

output "key_vault_name" {
  value = azurerm_key_vault.this.name
}

output "key_vault_uri" {
  description = "KEY_VAULT_URL de l'app"
  value       = azurerm_key_vault.this.vault_uri
}

output "secret_key_secret_id" {
  description = "ID sans version du secret SECRET_KEY"
  value       = azurerm_key_vault_secret.secret_key.versionless_id
}
