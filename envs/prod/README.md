# Environnement prod : exemples d'appel

Les valeurs de l'environnement restent dans [`envs/prod.tfvars`](../prod.tfvars) (aucun secret).
Les appels de modules se font dans le `main.tf` racine (câblage par Godwin).

## Module `storage`

Appel tel qu'il est câblé dans `main.tf` :

```hcl
module "storage" {
  source = "./modules/storage"

  resource_group_name = azurerm_resource_group.main.name # rg-cap90-prod-frc
  location            = azurerm_resource_group.main.location
  tags                = local.tags

  subnet_data_id = module.network.subnet_data_id # snet-data 10.0.2.0/24 (private endpoint)

  allowed_subnet_ids = [
    module.network.subnet_app_id,  # snet-app 10.0.1.0/24
    module.network.subnet_data_id, # snet-data 10.0.2.0/24
    module.network.subnet_func_id, # snet-func 10.0.3.0/24
  ]

  # IP publiques des déployeurs : variable racine (security.tf), jamais en dur dans un fichier versionné.
  allowed_ips = var.deployer_ips

  # Identité managée de l'application (module security) : reçoit les rôles
  # Storage Blob Data Contributor, Storage Table Data Contributor et Storage Blob Delegator.
  principal_ids = [module.security.app_identity_principal_id]

  name_prefix = "cap90prod" # -> stcap90prodfrc, ZRS

  # Valeurs par défaut, rappelées pour lisibilité :
  # create_private_endpoint       = true
  # public_network_access_enabled = true
  # shared_access_key_enabled     = true
}
```

Prérequis côté racine (en place) :

- les sous-réseaux `snet-app`, `snet-data` et `snet-func` ont le service endpoint `Microsoft.Storage`, nécessaire pour être acceptés dans les règles réseau du compte ;
- la variable `deployer_ips` (`list(string)`, définie dans `security.tf`) est renseignée hors Git, par exemple `TF_VAR_deployer_ips='["x.x.x.x"]'`.

Sortie utile pour l'application : `module.storage.storage_account_name` → `AZURE_STORAGE_ACCOUNT_NAME`.
