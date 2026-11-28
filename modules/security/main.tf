data "azurerm_client_config" "current" {}

locals {
  compact_prefix = replace(var.name_prefix, "-", "")
}

# ---------- Identité managée de l'application (user-assigned) ----------
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-${var.name_prefix}-app"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

# ---------- Azure Container Registry ----------
resource "azurerm_container_registry" "this" {
  name                          = "acr${local.compact_prefix}" # alphanumérique, unique dans Azure
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = "Basic" # Basic : pas de réseau privé, mais suffisant et peu coûteux
  admin_enabled                 = false   # pas de compte admin : authentification par identité uniquement
  public_network_access_enabled = true
  tags                          = var.tags
}

resource "azurerm_role_assignment" "acr_pull_app" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_role_assignment" "acr_push_ci" {
  for_each             = toset(var.acr_push_principal_ids)
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = each.value
}

# ---------- Key Vault (modèle RBAC, pas d'access policies) ----------
resource "azurerm_key_vault" "this" {
  name                          = "kv-${var.name_prefix}" # 3 à 24 caractères
  resource_group_name           = var.resource_group_name
  location                      = var.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  soft_delete_retention_days    = 7
  purge_protection_enabled      = false # volontaire : permet destroy/redeploy en environnement étudiant
  public_network_access_enabled = true

  network_acls {
    default_action             = "Deny"
    bypass                     = "AzureServices"
    ip_rules                   = var.deployer_ips
    virtual_network_subnet_ids = [var.subnet_app_id] # nécessite Microsoft.KeyVault sur snet-app
  }

  tags = var.tags
}

# Celui qui déploie peut écrire les secrets
resource "azurerm_role_assignment" "kv_deployer" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# L'application ne peut que LIRE les secrets
resource "azurerm_role_assignment" "kv_app_reader" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

# ---------- Secret applicatif généré (jamais dans le code ni les .tfvars) ----------
resource "random_password" "secret_key" {
  length  = 50
  special = false
}

resource "azurerm_key_vault_secret" "secret_key" {
  name         = "secret-key"
  value        = random_password.secret_key.result
  key_vault_id = azurerm_key_vault.this.id
  tags         = var.tags

  depends_on = [azurerm_role_assignment.kv_deployer]
}

# ---------- Journaux d'audit du Key Vault ----------
resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "diag-kv"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "AuditEvent"
  }
}
