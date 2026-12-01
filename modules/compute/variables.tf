variable "name_suffix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "subnet_app_id" {
  description = "Sous-réseau de la VM (sortie du module network)"
  type        = string
}

variable "lb_backend_pool_id" {
  description = "Pool backend du Load Balancer (sortie du module network)"
  type        = string
}

variable "vm_size" {
  description = "Taille de la VM (série B bloquée sur Azure for Students)"
  type        = string
  default     = "Standard_F1als_v7"
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "app_port" {
  description = "Port de l'application sur la VM"
  type        = number
  default     = 8000
}

# --- Branchement de l'application (modules security et storage) ---
variable "app_identity_id" {
  description = "ID de l'identité user-assigned de l'app (module security), attachée à la VM"
  type        = string
}

variable "app_identity_client_id" {
  description = "client_id de l'identité de l'app (AZURE_CLIENT_ID du conteneur)"
  type        = string
}

variable "acr_name" {
  description = "Nom de l'ACR, sans .azurecr.io"
  type        = string
}

variable "app_image" {
  description = "Image complète à lancer, ex. acrcap90prodfrc.azurecr.io/cap90:<sha>"
  type        = string
}

variable "key_vault_name" {
  description = "Key Vault qui contient le secret secret-key (SECRET_KEY de l'app)"
  type        = string
}

variable "storage_account_name" {
  description = "Compte de stockage de l'app (AZURE_STORAGE_ACCOUNT_NAME du conteneur et de la Function)"
  type        = string
}

# --- Function (Flex Consumption) ---
variable "subnet_func_id" {
  description = "Sous-réseau délégué de la Function (sortie du module network)"
  type        = string
}

variable "app_insights_connection_string" {
  description = "Chaîne de connexion Application Insights (module monitoring)"
  type        = string
  sensitive   = true
}

variable "function_deployer_principal_ids" {
  description = "Principals autorisés à déployer le code de la Function (identité OIDC de la CI)"
  type        = list(string)
  default     = []
}
