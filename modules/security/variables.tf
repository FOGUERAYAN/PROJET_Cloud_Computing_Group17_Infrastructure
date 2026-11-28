variable "name_prefix" {
  description = "Préfixe de nommage, ex. cap90-prod-frc"
  type        = string
}

variable "resource_group_name" {
  description = "Groupe de ressources cible"
  type        = string
}

variable "location" {
  description = "Région Azure (francecentral)"
  type        = string
  default     = "francecentral"
}

variable "tags" {
  description = "Tags obligatoires : owner, project, environment"
  type        = map(string)
}

variable "subnet_app_id" {
  description = "ID de snet-app (autorisé sur le Key Vault via service endpoint)"
  type        = string
}

variable "deployer_ips" {
  description = "IP publiques des déployeurs, sans /32 (injectées via TF_VAR_deployer_ips)"
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  description = "Workspace Log Analytics pour les diagnostic settings"
  type        = string
}

variable "acr_push_principal_ids" {
  description = "Principals autorisés à pousser dans l'ACR (app Entra OIDC de la CI)"
  type        = list(string)
  default     = []
}
