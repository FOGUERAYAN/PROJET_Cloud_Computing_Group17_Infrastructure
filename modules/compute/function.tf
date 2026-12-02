# Azure Function (plan Flex Consumption) : minuteur nocturne de Cap90 (purge des annonces, rappels).
# Le code (dossier function/ du dépôt app) est déployé par la CI de Rayan ; ici on crée l'infrastructure.

# Identité séparée de celle de l'app (moindre privilège, choix de Maroua)
resource "azurerm_user_assigned_identity" "func" {
  name                = "id-${var.name_suffix}-func"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# Stockage d'exécution de la Function : paquet déployé + verrous du minuteur (AzureWebJobsStorage)
resource "azurerm_storage_account" "func" {
  name                            = "st${replace(var.name_suffix, "-", "")}fn" # stcap90prodfrcfn
  location                        = var.location
  resource_group_name             = var.resource_group_name
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = var.tags
}

resource "azurerm_storage_container" "func_deploy" {
  name                  = "app-package"
  storage_account_id    = azurerm_storage_account.func.id
  container_access_type = "private"
}

# L'identité de la Function lit et écrit dans son stockage d'exécution, sans clé
resource "azurerm_role_assignment" "func_runtime_storage" {
  scope                = azurerm_storage_account.func.id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = azurerm_user_assigned_identity.func.principal_id
}

resource "azurerm_service_plan" "func" {
  name                = "asp-${var.name_suffix}-func"
  location            = var.location
  resource_group_name = var.resource_group_name
  os_type             = "Linux"
  sku_name            = "FC1" # Flex Consumption
  tags                = var.tags
}

resource "azurerm_function_app_flex_consumption" "func" {
  name                = "func-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  service_plan_id     = azurerm_service_plan.func.id
  https_only          = true
  tags                = var.tags

  # Déploiement du code dans le conteneur app-package, avec l'identité (pas de clé)
  storage_container_type            = "blobContainer"
  storage_container_endpoint        = "${azurerm_storage_account.func.primary_blob_endpoint}${azurerm_storage_container.func_deploy.name}"
  storage_authentication_type       = "UserAssignedIdentity"
  storage_user_assigned_identity_id = azurerm_user_assigned_identity.func.id

  runtime_name          = "python"
  runtime_version       = "3.12"
  instance_memory_in_mb = 2048

  # Un minuteur nocturne n'a pas besoin de monter haut (remarque de Rayan sur la #34)
  maximum_instance_count = 10

  # Intégration VNet : la Function sort par snet-func (stockage via service endpoint et private endpoint)
  virtual_network_subnet_id = var.subnet_func_id

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.func.id]
  }

  # Variables du contrat (README de function/ dans le dépôt app)
  app_settings = {
    STORAGE_MODE                     = "azure"
    AZURE_STORAGE_ACCOUNT_NAME       = var.storage_account_name
    AZURE_CLIENT_ID                  = azurerm_user_assigned_identity.func.client_id
    AzureWebJobsStorage__accountName = azurerm_storage_account.func.name
    AzureWebJobsStorage__credential  = "managedidentity"
    AzureWebJobsStorage__clientId    = azurerm_user_assigned_identity.func.client_id
  }

  site_config {
    application_insights_connection_string = var.app_insights_connection_string
  }

  # Le provider ajoute à la création un AzureWebJobsStorage à clé vide (AccountKey=;) qui passe
  # avant les paramètres d'identité et empêche le host de démarrer. Le workflow de déploiement
  # le supprime ; Terraform ne doit jamais le remettre.
  lifecycle {
    ignore_changes = [app_settings["AzureWebJobsStorage"]]
  }

  depends_on = [azurerm_role_assignment.func_runtime_storage]
}

# La CI de Rayan (id-cap90-github) déploie le code de la Function
resource "azurerm_role_assignment" "func_deployer" {
  for_each             = toset(var.function_deployer_principal_ids)
  scope                = azurerm_function_app_flex_consumption.func.id
  role_definition_name = "Website Contributor"
  principal_id         = each.value
}
