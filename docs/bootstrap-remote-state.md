# Initialisation manuelle du remote state

Seule opération faite hors Terraform (autorisée par le sujet). Faite une seule fois, le 24/11/2026, par Godwin.

## Ressources créées

| Ressource | Nom | Réglages |
|---|---|---|
| Groupe de ressources | `rg-cap90-tfstate` | `francecentral` |
| Compte de stockage | `sttfstatecap90gd` | Standard_LRS, StorageV2, TLS 1.2 minimum, accès public aux blobs désactivé, HTTPS uniquement |
| Conteneur Blob | `tfstate` | privé |

## Commandes (Azure CLI)

```
az login
az account show
az storage account check-name --name sttfstatecap90gd
az group create --name rg-cap90-tfstate --location francecentral
az storage account create --name sttfstatecap90gd --resource-group rg-cap90-tfstate --location francecentral --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 --allow-blob-public-access false
az storage container create --name tfstate --account-name sttfstatecap90gd --auth-mode key
```

## Choix et justification

- **Pourquoi à la main :** Terraform a besoin que le stockage de son état existe avant son premier `terraform init`. Le sujet autorise cette seule opération manuelle, à condition de la documenter.
- **Réplication LRS :** le fichier d'état est petit et l'infrastructure peut être recréée à partir du code ; une réplication plus chère n'apporte rien ici.
- **Verrouillage (locking) :** assuré nativement par Azure. Terraform pose un bail (lease) sur le blob pendant chaque `plan`/`apply`, ce qui empêche deux exécutions simultanées.
- **Hors de Git :** le fichier d'état contient des identifiants internes et potentiellement des valeurs sensibles ; il n'est jamais versionné.
- **Non géré par Terraform :** `terraform destroy` ne supprime pas ce groupe de ressources, ce qui protège l'historique de l'état.

## Prérequis de l'abonnement (à faire une fois, avant le premier apply)

Ce n'est pas une ressource mais un réglage de l'abonnement : il faut activer le fournisseur `Microsoft.App`. La Function Flex Consumption s'intègre au VNet par `snet-func`, délégué à `Microsoft.App/environments`. Sans ce fournisseur, la création de la Function échoue en boucle (erreur `ServiceAssociationLink` dans le journal d'activité) et Terraform abandonne au bout de 30 minutes.

```
az provider register --namespace Microsoft.App --wait
az provider show --namespace Microsoft.App --query registrationState -o tsv
```

La deuxième commande doit afficher `Registered`.

## Variables à définir avant chaque plan / apply (hors Git)

```
set ARM_SUBSCRIPTION_ID=<id de l'abonnement>
set TF_VAR_alert_email=<e-mail des alertes>
set TF_VAR_acr_push_principal_ids=["<principal_id de id-cap90-github>"]
set TF_VAR_deployer_ips=["<IP publique de la personne qui applique, sans /32>"]
```

Ces variables disparaissent à la fermeture du terminal : il faut les redéfinir à chaque nouvelle session.

## Limites connues et contournements

### IP du déployeur qui change

Le Key Vault et le compte de stockage n'acceptent que `snet-app`, `snet-func` et les IP de `deployer_ips`. Une IP domestique change régulièrement. Avec une nouvelle IP, `terraform plan` échoue en 403 (`ForbiddenByFirewall`) car il ne peut plus lire le secret ni les tables. Il faut d'abord ajouter la nouvelle IP par Azure CLI (plan de gestion, non bloqué par ces pare-feux), puis relancer le plan, qui retire l'ancienne IP :

```
az keyvault network-rule add --name kv-cap90-prod-frc --ip-address <nouvelle IP>
az storage account network-rule add --account-name stcap90prodfrc --resource-group rg-cap90-prod-frc --ip-address <nouvelle IP>
set TF_VAR_deployer_ips=["<nouvelle IP>"]
```

En production, les apply se feraient depuis la CI ou depuis une machine à IP fixe.

### Paramètre AzureWebJobsStorage ajouté par le provider (Function)

À la création de la Function, la ressource `azurerm_function_app_flex_consumption` ajoute d'elle-même un paramètre `AzureWebJobsStorage` qui contient une chaîne de connexion à clé vide (`AccountKey=;`). Le runtime le lit avant les paramètres d'identité (`AzureWebJobsStorage__accountName`, `__credential`, `__clientId`) et le host ne démarre pas (erreur 500 au déclenchement, `Bad Request` sur la lecture des clés). Contournement : supprimer ce paramètre, ce que fait aussi le workflow de déploiement de la Function avant chaque déploiement.

```
az functionapp config appsettings delete -n func-cap90-prod-frc -g rg-cap90-prod-frc --setting-names AzureWebJobsStorage -o none
```

### VM Spot

Le quota de la famille `StandardFalsv7Family` vaut 0 sur Azure for Students (demande d'augmentation refusée). La VM est donc en Spot, sur le quota « low-priority ». En cas d'éviction, elle est éteinte, pas supprimée, et on la relance :

```
az vm start --resource-group rg-cap90-prod-frc --name vm-cap90-prod-frc
```

## Pour supprimer (fin du projet uniquement)

```
az group delete --name rg-cap90-tfstate
```
