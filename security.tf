# --- P2 (Maroua) : supervision, sécurité et gouvernance ---

variable "alert_email" {
  description = "E-mail de notification des alertes (via TF_VAR_alert_email)"
  type        = string
}

variable "deployer_ips" {
  description = "IP publiques des déployeurs, sans /32 (via TF_VAR_deployer_ips)"
  type        = list(string)
  default     = []
}

variable "acr_push_principal_ids" {
  description = "principal_id de l'app Entra de la CI (rôle AcrPush)"
  type        = list(string)
  default     = []
}

module "monitoring" {
  source = "./modules/monitoring"

  name_prefix         = local.name_suffix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  resource_group_id   = azurerm_resource_group.main.id
  tags                = local.tags

  alert_email = var.alert_email
  health_url  = "http://cap90-prod-frc.francecentral.cloudapp.azure.com/health"
}

module "security" {
  source = "./modules/security"

  name_prefix         = local.name_suffix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  subnet_app_id              = module.network.subnet_app_id
  deployer_ips               = var.deployer_ips
  log_analytics_workspace_id = module.monitoring.log_analytics_workspace_id
  acr_push_principal_ids     = var.acr_push_principal_ids
}