variable "name_prefix" {
  description = "Préfixe de nommage, ex. cap90-prod-frc"
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "resource_group_id" {
  description = "ID du groupe de ressources (portée du budget)"
  type        = string
}

variable "location" {
  type    = string
  default = "francecentral"
}

variable "tags" {
  type = map(string)
}

variable "alert_email" {
  description = "E-mail de notification des alertes (variable d'environnement, pas dans un tfvars versionné)"
  type        = string
}

variable "health_url" {
  description = "URL publique du endpoint de santé, ex. http://cap90-prod-frc.francecentral.cloudapp.azure.com/health"
  type        = string
}

variable "budget_amount" {
  description = "Budget mensuel en USD"
  type        = number
  default     = 50
}

variable "budget_start_date" {
  description = "Premier jour d'un mois, format 2026-11-01T00:00:00Z"
  type        = string
  default     = "2026-11-01T00:00:00Z"
}

variable "latency_threshold_ms" {
  type    = number
  default = 2000
}
