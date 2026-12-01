# Chef d'orchestre : crée le groupe de ressources et appelle chaque module.
# Convention de nommage : <type>-<projet>-<env>-<région>  (ex. rg-cap90-prod-frc)

locals {
  name_suffix = "${var.project}-${var.environment}-${var.location_short}"

  # Tags obligatoires (owner, project, environment), appliqués à TOUTES les ressources.
  # Liste à valider avec Maroua (elle écrit la Policy qui les impose).
  tags = {
    owner       = var.owner
    project     = var.project
    environment = var.environment
  }
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${local.name_suffix}"
  location = var.location
  tags     = local.tags
}

# --- P1 : réseau ---
module "network" {
  source = "./modules/network"

  name_suffix         = local.name_suffix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  vnet_address_space = var.vnet_address_space
  subnet_app_prefix  = var.subnet_app_prefix
  subnet_data_prefix = var.subnet_data_prefix
  subnet_func_prefix = var.subnet_func_prefix
}

# --- P1 : calcul (VM + Function) ---
module "compute" {
  source = "./modules/compute"

  name_suffix         = local.name_suffix
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  subnet_app_id      = module.network.subnet_app_id
  lb_backend_pool_id = module.network.lb_backend_pool_id

  # Application : identité et ACR (module security), stockage (module storage)
  app_identity_id        = module.security.app_identity_id
  app_identity_client_id = module.security.app_identity_client_id
  acr_name               = module.security.acr_name
  app_image              = "${module.security.acr_login_server}/cap90:${var.app_image_tag}"
  key_vault_name         = module.security.key_vault_name
  storage_account_name   = module.storage.storage_account_name

  # Function : sous-réseau délégué, journaux App Insights, déploiement par la CI (id-cap90-github)
  subnet_func_id                  = module.network.subnet_func_id
  app_insights_connection_string  = module.monitoring.app_insights_connection_string
  function_deployer_principal_ids = var.acr_push_principal_ids
}

# --- P3 (Hafsatou) : stockage ---
module "storage" {
  source = "./modules/storage"

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = local.tags

  subnet_data_id     = module.network.subnet_data_id
  allowed_subnet_ids = [module.network.subnet_app_id, module.network.subnet_data_id, module.network.subnet_func_id]

  # IP des déployeurs (variable racine définie dans security.tf, via TF_VAR_deployer_ips).
  allowed_ips = var.deployer_ips

  # Rôles Storage Blob/Table Data Contributor et Blob Delegator pour l'identité de l'application.
  principal_ids = [module.security.app_identity_principal_id]

  # Rôles Table et Blob Data Contributor (sans Blob Delegator) pour l'identité séparée de la Function.
  function_principal_ids = [module.compute.function_principal_id]

  name_prefix = "cap90prod" # stcap90prodfrc, ZRS
}

# --- P2 (Maroua) : sécurité et supervision ---
# module "security"   { source = "./modules/security" ... }
# module "monitoring" { source = "./modules/monitoring" ... }
