# Cap90 – Infrastructure Azure (Terraform)

Infrastructure as Code du projet Cloud Computing (JUNIA ISEN, équipe 17). Elle déploie sur Microsoft Azure l'application **Cap90**, qui accompagne les nouveaux arrivants en France pendant leurs trois premiers mois.

- Dépôt de l'application : [PROJET-Cloud_Computing_Group17](https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17)
- Rapport : [`docs/`](docs/)
- Règles de travail : [CONTRIBUTING.md](CONTRIBUTING.md)

## Équipe

| Membre | Périmètre | Modules |
|---|---|---|
| Godwin | Réseau, calcul, remote state | `network`, `compute` |
| Maroua | Sécurité, gouvernance, supervision, coûts | `security`, `monitoring` |
| Hafsatou | Application, stockage | `storage` |
| Rayan | Git, CI/CD, rapport | `.github/`, `docs/` |

## Structure du dépôt

```
.
├── .github/
│   ├── workflows/ci.yml          # CI : fmt, validate, tflint, gitleaks
│   └── pull_request_template.md
├── modules/
│   ├── network/                  # VNet, sous-réseaux, NSG, Load Balancer, NAT
│   ├── compute/                  # VM (ou VMSS), Azure Function
│   ├── storage/                  # Blob, Table, cycle de vie
│   ├── security/                 # Managed Identity, Key Vault, RBAC, Policy
│   └── monitoring/               # Log Analytics, App Insights, alertes, dashboard
├── envs/                         # prod.tfvars (configuration prod, sans secret) ; prod/README.md (exemples d'appel des modules)
├── docs/                         # rapport et schémas draw.io
├── .tflint.hcl
└── CONTRIBUTING.md
```

Les fichiers racine (`backend.tf`, `providers.tf`, `main.tf`, `variables.tf`, `outputs.tf`) et `envs/prod.tfvars` sont ceux de Godwin. Le module racine est à la **racine du dépôt** : les appels de modules se font dans `main.tf`.

## Contrat d'interface

Noms partagés entre l'application et l'infrastructure. **On ne les modifie pas sans prévenir toute l'équipe** (PR + message sur le groupe).

### Valeurs

| Élément | Valeur | Fourni par |
|---|---|---|
| Région Azure | `francecentral` | Godwin |
| Port de l'application | `8000` (fixé dans le Dockerfile, pas de variable `PORT`) | Hafsatou |
| Sonde de santé | `GET /health` → HTTP 200 (sonde HTTP du Load Balancer, port 8000) | Hafsatou |
| Entrée publique | IP publique Standard et Load Balancer Standard : **port 80 public → port 8000 de la VM**, en HTTP. Nom DNS `cap90-prod-frc.francecentral.cloudapp.azure.com`, sortie racine `app_url` | Godwin |
| Sortie Internet de la VM | passerelle NAT sur `snet-app` (et sur `snet-func` pour la Function : Application Insights, runtime) ; la VM n'a pas d'IP publique ; `disable_outbound_snat = true` sur la règle du LB | Godwin |
| Image Docker | `acrcap90prodfrc.azurecr.io/cap90:<sha du commit>` (un tag par commit, pas de `latest`). Utilisateur non root, port 8000. | Hafsatou / Maroua |
| VNet | `10.0.0.0/16` | Godwin |
| Sous-réseau app | `snet-app` `10.0.1.0/24` | Godwin |
| Sous-réseau data | `snet-data` `10.0.2.0/24` | Godwin |
| Sous-réseau Function | `snet-func` `10.0.3.0/24`, délégué à `Microsoft.App/environments` (Function Flex Consumption intégrée au VNet), service endpoint `Microsoft.Storage`, pas de NSG ; sortie `subnet_func_id` | Godwin |
| Service endpoint | `Microsoft.Storage` sur `snet-app`, `snet-data` et `snet-func`, `Microsoft.KeyVault` sur `snet-app` ; network policies activées sur `snet-data` (PR réseau de Godwin, à merger **avant** celle du stockage) | Godwin |
| Private endpoint | `blob` dans `snet-data`, zone `privatelink.blob.core.windows.net` ; tables par le service endpoint `Microsoft.Storage` des sous-réseaux (pas de private endpoint `table`) ; le NSG de `snet-data` protège le private endpoint | Hafsatou / Godwin |
| Compte de stockage | `stcap90prodfrc` (`st` + `name_prefix` + `frc`, avec `name_prefix = "cap90prod"`), réplication ZRS (disponibilité vérifiée en `francecentral` sur l'abonnement) | Hafsatou |
| Conteneurs Blob | `coffre`, `annonces-photos`, `medias-lille` | Hafsatou |
| Tables | `profils`, `etapes`, `annonces`, `heures` | Hafsatou |
| Tags obligatoires | `owner`, `project`, `environment` | Maroua |
| ACR | créé dans le module `security` : `acrcap90prodfrc` (sorties `acr_name`, `acr_login_server`, `acr_id`) | Maroua |
| Identité de la Function | identité managée **séparée** de celle de l'application (moindre privilège), créée dans le module `compute` (`id-cap90-prod-frc-func`) avec son compte de stockage d'exécution ; rôles : `Storage Table Data Contributor` et `Storage Blob Data Contributor` sur le compte de l'application, `Storage Blob Data Owner` sur son stockage d'exécution. Son `client_id` va dans `AZURE_CLIENT_ID` de la Function | Godwin |
| Identité de l'application | identité managée **user-assigned** du module `security` (sorties `id`, `client_id`, `principal_id`) | Maroua |
| Key Vault | `kv-cap90-prod-frc`, en RBAC, pare-feu `Deny` (autorisé : `snet-app` et les IP de `deployer_ips`) ; secret `secret-key` généré par Terraform ; sortie `key_vault_uri` | Maroua |
| Remote state | groupe `rg-cap90-tfstate`, compte `sttfstatecap90gd`, conteneur `tfstate`, clé `prod.terraform.tfstate` (voir [bootstrap](docs/bootstrap-remote-state.md)) | Godwin |

### Variables d'environnement du conteneur

| Variable | Valeur | Statut | Fournie par |
|---|---|---|---|
| `STORAGE_MODE` | `azure` | lue par l'app | Godwin (compute) |
| `AZURE_STORAGE_ACCOUNT_NAME` | `module.storage.storage_account_name` (remplace `STORAGE_ACCOUNT_NAME`) | lue par l'app | Hafsatou |
| `SECRET_KEY` | injectée depuis le Key Vault, obligatoire (l'app refuse de démarrer sans elle) | lue par l'app | Maroua |
| `KEY_VAULT_URL` | URL du Key Vault | prévue, pas encore lue | Maroua |
| `APPLICATIONINSIGHTS_CONNECTION_STRING` | chaîne de connexion Application Insights | prévue, pas encore lue | Maroua |
| `AZURE_CLIENT_ID` | client ID de l'identité | seulement si l'identité est user-assigned (lu par `DefaultAzureCredential`) | Maroua |
| `PHOTOS_CONTACT` | contact de l'équipe | facultative (script de photos, hors VM) | Hafsatou |

### Sorties attendues des modules

| Sortie | Fournie par |
|---|---|
| `module.network.subnet_app_id`, `module.network.subnet_data_id`, `module.network.lb_backend_pool_id`, `module.network.app_fqdn` (et `azurerm_resource_group.main` pour le groupe de ressources) ; sortie racine `app_url` | Godwin |
| `module.security.app_identity_id`, `module.security.app_identity_client_id`, `module.security.app_identity_principal_id` | Maroua |
| `module.security.acr_name`, `module.security.acr_login_server`, `module.security.key_vault_uri`, `module.security.key_vault_name`, `module.monitoring.app_insights_connection_string` (sensible) | Maroua |
| `module.network.subnet_func_id` (à ajouter dans `allowed_subnet_ids` du module `storage`) | Godwin |
| `module.compute.vm_name`, `module.compute.vm_private_ip` ; sortie racine `vm_name` ; `module.compute.function_app_name` et sortie racine `function_app_name` (`func-cap90-prod-frc`, variable GitHub `FUNCTION_APP_NAME` de la CI), `module.compute.function_principal_id` ; la VM utilise l'identité de l'application : `vm_principal_id` n'existe plus, voir `module.security.app_identity_principal_id` | Godwin |
| `storage_account_name`, `storage_account_id`, `primary_blob_endpoint`, `container_names`, `table_names` | Hafsatou |

Variable racine `deployer_ips` (`list(string)`) : IP du déployeur autorisées sur le compte de stockage. Elle est **déjà déclarée à la racine** (`security.tf`, PR #22) : la PR du module `storage` la réutilise sans la redéclarer. Saisie **sans `/32`** (Azure refuse ce suffixe) et renseignée **hors Git** (`TF_VAR_deployer_ips='["x.x.x.x"]'`).

Le câblage du module `storage` dans le `main.tf` racine est fait par Hafsatou, avec les noms de Godwin (`module.network.subnet_data_id`, `module.network.subnet_app_id`, `azurerm_resource_group.main`). Ordre de merge : réseau (Godwin), puis stockage (Hafsatou), sinon l'`apply` du stockage échoue.

### Calcul (module `compute`)

- VM Ubuntu 24.04 Gen2 `vm-cap90-prod-frc` (`Standard_F1als_v7`, la série B est bloquée sur Azure for Students), carte réseau dans `snet-app` **sans IP publique**, membre du pool `bepool-app`. Aucun port 22 ouvert : la clé SSH est générée par Terraform (`tls_private_key`, présente uniquement dans le state) et l'accès d'urgence se fait par la console série.
- **VM Spot** (`priority = "Spot"`, `eviction_policy = "Deallocate"`, `max_bid_price = -1`) : Azure for Students a un quota de 0 vCPU sur la famille `Falsv7` (demande d'augmentation refusée), mais 3 vCPU de quota *low-priority* utilisables en Spot. En cas d'éviction la VM est éteinte, pas supprimée : l'application est indisponible jusqu'à `az vm start`. Vérifier que la VM tourne avant la démo.
- Identité : la VM porte l'identité **user-assigned** de l'application (`identity_ids = [module.security.app_identity_id]`), qui a `AcrPull`, `Key Vault Secrets User` et les rôles Storage.
- Démarrage (`cloud-init`, PR #28) : installe Docker et Azure CLI, puis `/opt/cap90/start.sh` : `az login --identity`, `az acr login`, lecture du secret `secret-key` dans le Key Vault (12 essais toutes les 15 s, le temps que les rôles se propagent), puis `docker run` de l'image `<acr_login_server>/cap90:<app_image_tag>` avec `STORAGE_MODE=azure`, `AZURE_STORAGE_ACCOUNT_NAME`, `AZURE_CLIENT_ID` et `SECRET_KEY` (en mémoire, jamais écrit sur le disque ni dans les journaux).
- Version de l'application : variable racine `app_image_tag` (sha du commit publié par la CI, pas de `latest`), renseignée dans `envs/prod.tfvars`. Pour déployer une nouvelle version, changer ce tag : la VM est recréée avec la nouvelle image (environ 5 minutes de coupure).
- La VM a besoin de la sortie NAT (installation de Docker, puis pull de l'image) : LB, NAT et VM sont appliqués ensemble.

### Function (module `compute`, `function.tf`, PR #34)

- `func-cap90-prod-frc` : plan Flex Consumption (`asp-cap90-prod-frc-func`, FC1), Python 3.12, 2048 Mo, 10 instances maximum, HTTPS seulement, intégrée au VNet par `snet-func`. Minuteur quotidien à 03:00 UTC (code du dossier `function/` de l'application, déployé par la CI : workflow `deploy-function.yml`).
- Identité **séparée** `id-cap90-prod-frc-func` (user-assigned). Son stockage d'exécution `stcap90prodfrcfn` (conteneur `app-package`, paquet déployé et verrous du minuteur) est accédé sans clé : `AzureWebJobsStorage__credential = managedidentity`, rôle `Storage Blob Data Owner`.
- Variables de la Function : `STORAGE_MODE=azure`, `AZURE_STORAGE_ACCOUNT_NAME`, `AZURE_CLIENT_ID` (client_id de l'identité de la Function), `AzureWebJobsStorage__accountName`, `__credential` et `__clientId` ; chaîne Application Insights par `site_config`.
- Rôles sur le stockage de l'application : `function_principal_ids` du module `storage` (`Blob Data Contributor` et `Table Data Contributor`, sans `Blob Delegator`). Rôle `Website Contributor` pour `id-cap90-github` sur la Function (`function_deployer_principal_ids`, alimentée par `acr_push_principal_ids`) pour le déploiement OIDC.
- Réseau : blob par le private endpoint (règle `Allow-HTTPS-From-Func` sur `nsg-data`), tables par le service endpoint de `snet-func`, sortie Internet par la NAT.

### Gouvernance : tags

Policy intégrée « Inherit a tag from the resource group if missing » pour `owner`, `project` et `environment`, avec l'effet `modify` (PR #30 de Maroua, mergée après l'apply de la VM et de la Function) : un `deny` aurait bloqué le disque système de la VM, créé sans tags par Azure. Les identités des assignations ont `Contributor` limité au groupe de ressources (rôle listé par la définition) et une *remediation task* rattrape les ressources existantes.

### Rôles du stockage

Le module `storage` a deux variables : `principal_ids` (application : `Blob Data Contributor`, `Table Data Contributor`, `Blob Delegator`) et `function_principal_ids` (Function : `Blob Data Contributor` et `Table Data Contributor` seulement). Une identité ne doit pas figurer dans les deux listes (erreur 409 à l'apply).

### Notes

- `STORAGE_MODE` vaut `memoire` (défaut), `azurite` ou `azure`. En production : `azure`, avec `DefaultAzureCredential` (identité managée).
- Rôles de l'identité sur le compte de stockage : `Storage Blob Data Contributor`, `Storage Table Data Contributor` et `Storage Blob Delegator` (liens de partage de 24 h en User Delegation SAS).
- Le compte de stockage refuse tout accès par défaut (`default_action = Deny`) : l'application y accède par le private endpoint blob de `snet-data` et par le service endpoint pour les tables, le déployeur par `deployer_ips`.

## CI

Le workflow [`ci.yml`](.github/workflows/ci.yml) s'exécute sur chaque Pull Request vers `main` et sur chaque push sur `main` :

| Job | Vérifications |
|---|---|
| `terraform` | `terraform fmt -check`, `terraform init -backend=false`, `terraform validate`, `tflint` |
| `gitleaks` | recherche de secrets dans tout l'historique Git |

`init -backend=false` permet de valider la configuration sans se connecter à Azure.

## Prérequis

- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.9
- [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), connecté avec `az login` à l'abonnement Azure for Students de l'équipe
- Un rôle suffisant sur l'abonnement (Contributor + User Access Administrator pour les attributions RBAC)

## Initialisation du remote state (action manuelle)

> Section complétée par Godwin : commandes `az` de création du groupe de ressources, du compte de stockage et du conteneur `tfstate`. C'est la seule action manuelle autorisée par le sujet. Le verrouillage est assuré par le bail (lease) natif des blobs Azure.

## Déploiement

> À compléter quand les modules sont prêts.

```bash
terraform init
terraform plan  -var-file=envs/prod.tfvars
terraform apply -var-file=envs/prod.tfvars
```

## Destruction

```bash
terraform destroy -var-file=envs/prod.tfvars
```

Le compte de stockage du remote state n'est pas géré par Terraform : il se supprime à part (voir la section d'initialisation).
