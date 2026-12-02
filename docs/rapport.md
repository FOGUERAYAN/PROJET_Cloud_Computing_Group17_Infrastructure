# Cap90 – Rapport de rendu

Projet Cloud Computing, JUNIA ISEN, équipe 17. Rendu : 7 décembre 2026.

> Brouillon vivant. Les sections 2, 6, 9 et 10 sont rédigées par Rayan. Pour les autres, on garde ici les décisions prises, à reprendre par leur auteur.

## 1. Contexte et objectifs

*(Hafsatou)*

## 2. Vue d'ensemble de l'architecture

*(Rayan, à compléter avec le schéma `docs/diagrams/`)*

- Application Flask (Python 3.12, Gunicorn, port 8000) dans un conteneur Docker, exécutée sur une VM Azure derrière un Load Balancer, sonde de santé `GET /health`.
- Données : un compte de stockage `stcap90prodfrc` (Blob : `coffre`, `annonces-photos`, `medias-lille` ; Table : `profils`, `etapes`, `annonces`, `heures`).
- Réseau : VNet `10.0.0.0/16`, sous-réseau app `10.0.1.0/24` et sous-réseau data `10.0.2.0/24`.
- Authentification de l'application aux services Azure : identité managée (`DefaultAzureCredential`), sans clé ni mot de passe.
- Infrastructure décrite en Terraform, découpée en modules `network`, `compute`, `storage`, `security`, `monitoring`. L'état est conservé dans un compte de stockage distinct (remote state).
- Les noms partagés entre l'application et l'infrastructure sont fixés dans le contrat d'interface (README du dépôt infrastructure).

## 3. Conception du stockage

*(Hafsatou. Décisions de l'équipe à intégrer)*

- Réplication **ZRS** conservée : sa disponibilité en `francecentral` a été vérifiée par Godwin sur l'abonnement de l'équipe, sans restriction.
- Private endpoint pour le **Blob** et, sur proposition de Godwin, un second pour les **Tables**, afin que tout le trafic de données passe par `snet-data`, protégé par le même NSG.
- La variable racine `deployer_ips` est déjà déclarée dans `security.tf` (PR #22 de Maroua) : le module de Hafsatou la réutilise sans la redéclarer. Les IP se saisissent **sans `/32`**, car Azure refuse ce suffixe dans `ip_rules`. La valeur est fournie hors Git (`TF_VAR_deployer_ips`).
- Hafsatou câble son module dans le `main.tf` racine, avec les noms de Godwin : `module.network.subnet_data_id`, `module.network.subnet_app_id` et `azurerm_resource_group.main`.

## 4. Conception du calcul

*(Godwin)*

### 4.1 Composants de calcul

| Composant | Service / SKU | Modèle | Fonction |
|---|---|---|---|
| Application web | VM Linux Standard F1als v7 en Spot (Ubuntu 24.04) | IaaS | Fait tourner le conteneur Cap90 (Flask + Gunicorn, port 8000), derrière le Load Balancer |
| Traitement asynchrone | Azure Function, plan Flex Consumption (FC1), Python 3.12 | Serverless | Minuteur nocturne : purge des annonces expirées et rappels aux utilisateurs |

### 4.2 Justification du modèle de calcul

Pour l'application web, on voulait garder la main sur la façon dont elle démarre : récupérer l'image dans notre ACR, lire le secret dans le Key Vault, et tout ça avec l'identité managée, sans aucun mot de passe. Une VM nous donne ce contrôle complet. Elle se place aussi naturellement dans notre VNet, derrière le Load Balancer et le NSG du subnet app, ce qui correspond exactement aux exigences réseau du sujet. Enfin, pour une application qui doit répondre en permanence, une seule petite VM reste l'option la moins chère.

Le choix de la taille, par contre, nous a été en partie imposé par Azure for Students. La série B, qu'on aurait prise en temps normal, est bloquée sur l'abonnement, et notre premier apply a échoué parce que le quota de la famille Falsv7 était à 0 vCPU. La demande d'augmentation a été refusée automatiquement. On est donc passés sur une VM Spot de même taille (`Standard_F1als_v7`), qui utilise le quota « low-priority » de 3 vCPU. Le prix maximum est fixé à -1, donc on ne paie jamais plus que le prix normal, et en cas d'éviction la VM est simplement éteinte (`eviction_policy = Deallocate`) : on la relance avec `az vm start`. C'est arrivé deux fois pendant le projet, le 28/11 et le 02/12.

Pour les tâches de nuit, garder une VM allumée 24 h/24 pour un traitement de quelques secondes n'avait pas de sens. Une Function en Flex Consumption ne coûte rien entre deux exécutions, et c'est le seul plan « Consumption » qui sait s'intégrer à un VNet : on en avait besoin, puisque notre compte de stockage est fermé à Internet.

### 4.3 Déploiement de l'application

L'image est construite par la CI du dépôt application. À chaque merge sur main, le workflow `publish.yml` construit l'image Docker et la pousse dans notre ACR (`acrcap90prodfrc`), taguée avec le SHA du commit : on n'utilise jamais le tag `latest`, ce qui permet de savoir exactement quelle version tourne. La CI se connecte à Azure par OIDC, sans aucun mot de passe : seuls les identifiants non sensibles de l'identité (client, tenant, abonnement) sont gardés dans les secrets GitHub.

Côté VM, tout se passe au premier démarrage grâce à cloud-init, que Terraform remplit avec les noms produits par les autres modules (ACR, Key Vault, stockage, identité). Le script installe Docker et Azure CLI, se connecte avec l'identité managée user-assigned de l'application (`az login --identity`), fait un `az acr login` grâce au rôle `AcrPull`, lit le secret `secret-key` dans le Key Vault grâce au rôle `Key Vault Secrets User`, puis lance le conteneur avec `docker run` en lui passant les variables d'environnement dont l'application a besoin (`STORAGE_MODE`, `AZURE_STORAGE_ACCOUNT_NAME`, `AZURE_CLIENT_ID` et `SECRET_KEY`). Le secret reste en mémoire : il n'est jamais écrit sur le disque de la VM.

On a dû ajouter des réessais sur chaque étape. Juste après un apply, les rôles RBAC mettent parfois plusieurs minutes à se propager, et la lecture du secret échouait au premier essai. Le script réessaie donc toutes les 15 secondes, et s'arrête en erreur plutôt que de lancer l'application avec une clé vide. Le conteneur est lancé avec la politique de redémarrage « always » de Docker : quand la VM redémarre après une éviction Spot, l'application repart toute seule.

Pour déployer une nouvelle version, on change le tag de l'image (`app_image_tag`) dans `envs/prod.tfvars` et on fait un `terraform apply`, qui recrée la VM avec la nouvelle image. Chaque déploiement est donc tracé dans Git. La Function, elle, est déployée par un workflow séparé (`deploy-function.yml`), lui aussi en OIDC.

### 4.4 Stratégie de mise à l'échelle (scaling)

| Composant | Type de scaling | Déclencheur / règle | Min / Max |
|---|---|---|---|
| Application web | Aucun en place : une seule VM (VMSS prévu, voir ci-dessous) | Manuel aujourd'hui ; avec un VMSS : CPU > 70 % pendant 5 min (ajout), < 30 % (retrait) | 1 / 1 (cible VMSS : 1 / 3) |
| Function | Automatique (Flex Consumption) | Minuteur : une exécution par nuit (pas de file d'attente) | 0 / 10 |

Pour être honnêtes, le scaling automatique de l'application n'est pas en place : on n'a qu'une VM, et le quota Spot de 3 vCPU ne laisse de toute façon pas beaucoup de marge sur Azure for Students. Si on devait le faire, on remplacerait la VM par un VMSS (Virtual Machine Scale Set) de la même taille, branché sur le même backend pool du Load Balancer et démarré avec le même cloud-init. On lui ajouterait une règle d'autoscale : une instance de plus quand le CPU moyen dépasse 70 % pendant 5 minutes, une de moins quand il redescend sous 30 %, avec un minimum de 1 et un maximum de 3 instances.

Le reste de l'architecture est déjà prêt pour ça. La sonde `/health` du Load Balancer n'envoie du trafic qu'aux instances saines, donc une nouvelle instance ne reçoit des requêtes qu'une fois l'application démarrée. Et l'application est sans état : les données sont dans le compte de stockage et la session est signée avec la même `SECRET_KEY` lue dans le Key Vault, donc plusieurs instances peuvent tourner en parallèle sans problème.

Pour la Function, le scaling est géré par Azure : elle descend à zéro instance entre deux exécutions. On a limité le nombre maximum d'instances à 10 (`maximum_instance_count`), parce qu'un minuteur qui tourne une fois par nuit n'a aucune raison de monter plus haut.

### 4.5 Comparaison avec les alternatives

| Critère | VM / VMSS | App Service | Container Apps | AKS | Functions |
|---|---|---|---|---|---|
| Contrôle | Élevé | Moyen | Moyen | Élevé | Faible |
| Effort de gestion | Élevé | Faible | Faible | Très élevé | Très faible |
| Scaling | Manuel (VM), autoscale avec un VMSS | Autoscale intégré au plan | Automatique, jusqu'à 0 | Pods et nœuds (HPA, autoscaler) | Automatique, jusqu'à 0 |
| Coût estimé | Faible (Spot), mais LB et NAT en plus | Moyen (plan payé en continu) | Faible, à l'usage | Fort (nœuds allumés en continu) | Très faible (à l'exécution) |
| Disponible sur Azure for Students | Oui, mais seulement en Spot (quota à 0 sinon) | Oui (non testé) | Oui, après avoir activé `Microsoft.App` (non testé) | Bloqué en pratique par le quota de vCPU (non testé) | Oui, Flex testé et déployé |
| Décision | Retenu pour l'application web | Non retenu : moins de contrôle, pas de NSG ni de LB à concevoir | Non retenu : bonne option, mais réseau moins explicite | Non retenu : trop lourd pour un seul conteneur | Retenu pour les tâches nocturnes |

## 5. Conception du réseau

*(Godwin)*

### 5.1 Diagramme réseau

![Schéma réseau : VNet, subnets, NSG, Load Balancer, NAT, private endpoint](diagrams/schema-reseau.png)

*Figure – schéma réseau (source modifiable : [`diagrams/schema-reseau.drawio`](diagrams/schema-reseau.drawio))*

Précision : le pare-feu du Key Vault autorise `snet-app` (service endpoint) et aussi les IP de `deployer_ips` (le déployeur qui écrit le secret), ce que le schéma ne détaille pas.

### 5.2 Plan d'adressage

| Élément | Nom | Plage CIDR | Adresses utilisables | Ressources hébergées |
|---|---|---|---|---|
| VNet | `vnet-cap90-prod-frc` | 10.0.0.0/16 | 65 531 | – |
| Subnet application | `snet-app` | 10.0.1.0/24 | 251 | VM de l'application (Spot), sortie par la NAT |
| Subnet données | `snet-data` | 10.0.2.0/24 | 251 | Private endpoint Blob du stockage (pas de NAT) |
| Subnet Function | `snet-func` | 10.0.3.0/24 | 251 | Intégration VNet de la Function (Flex), sortie par la NAT |

Azure réserve 5 adresses par subnet : un /24 donne donc 251 adresses utilisables.

### 5.3 Règles NSG (moindre privilège)

| NSG | Prio. | Nom | Sens | Source | Destination | Port | Action | Justification |
|---|---|---|---|---|---|---|---|---|
| nsg-app | 100 | Allow-App-From-Internet | In | Internet | snet-app | 8000 | Allow | Trafic web relayé par le LB (80 vers 8000) |
| nsg-app | 65001 | AllowAzureLoadBalancerInBound (défaut) | In | AzureLoadBalancer | snet-app | * (tous) | Allow | Sonde /health du LB (règle par défaut, valable pour tous les ports) |
| nsg-app | - | Aucune règle SSH | In | - | snet-app | 22 | Deny | Pas de SSH : run-command ou console série |
| nsg-app | 65500 | DenyAllInBound (défaut) | In | * | * | * | Deny | Tout le reste est refusé |
| nsg-data | 100 | Allow-HTTPS-From-App | In | snet-app | snet-data | 443 | Allow | VM vers le blob (private endpoint) |
| nsg-data | 110 | Allow-HTTPS-From-Func | In | snet-func | snet-data | 443 | Allow | Function vers le blob (private endpoint) |
| nsg-data | 4000 | Deny-VNet-Inbound | In | VirtualNetwork | * | * | Deny | Isole snet-data du reste du VNet |

### 5.4 Point d'entrée public

| Élément du Load Balancer | Configuration |
|---|---|
| SKU | Standard (Load Balancer et IP publique) |
| Frontend IP | IP publique statique `pip-lb-cap90-prod-frc`, nom DNS `cap90-prod-frc.francecentral.cloudapp.azure.com` |
| Backend pool | `bepool-app` : carte réseau de la VM dans snet-app |
| Sonde de santé | `probe-health` : HTTP GET /health sur le port 8000, toutes les 15 s |
| Règle de répartition | `rule-http-80` : TCP 80 vers 8000, SNAT sortant désactivé (la sortie passe par la NAT) |

### 5.5 Flux de communication utilisateur → données

![Flux numérotés d'une requête utilisateur et du traitement nocturne](diagrams/schema-flux.png)

*Figure – flux numérotés (source modifiable : [`diagrams/schema-flux.drawio`](diagrams/schema-flux.drawio))*

1. L'utilisateur envoie une requête HTTP vers l'IP publique du Load Balancer.
2. Le Load Balancer transmet la requête du port 80 vers le port 8000 de la VM du subnet app, seulement si la sonde /health la voit saine (trafic autorisé par nsg-app).
3. L'application obtient un jeton via sa Managed Identity.
4. Elle lit et écrit les données en HTTPS (port 443) : les blobs par le private endpoint de snet-data (autorisé par nsg-data), les tables par le service endpoint. Le secret, lui, a été lu une seule fois dans le Key Vault au démarrage.
5. Chaque nuit, la Function (snet-func) purge les annonces expirées et envoie les rappels, en passant elle aussi par le private endpoint ; ses sorties vers Internet (Application Insights), comme celles de la VM, passent par la passerelle NAT.
6. La réponse revient à l'utilisateur par le Load Balancer.

## 6. Ingénierie Cloud Native

*(Rayan)*

### 6.1 Organisation du code

Deux dépôts publics : l'application et l'infrastructure. Le développement est en trunk-based : branches courtes (`feat/…`, `fix/…`, `docs/…`, `ci/…`), messages en Conventional Commits, un modèle de Pull Request commun. L'application respecte les principes 12-Factor : toute la configuration passe par des variables d'environnement, aucune clé n'est écrite dans le code.

### 6.2 Intégration continue

| Dépôt | Job | Vérifications |
|---|---|---|
| Application | `lint-test` | `ruff check`, `ruff format --check`, `pytest` (233 tests) |
| Application | `docker-build` | construction de l'image, vérification qu'elle tourne en utilisateur non root, démarrage du conteneur puis `GET /health` = 200 |
| Application | `gitleaks` | recherche de secrets dans tout l'historique Git |
| Infrastructure | `terraform` | `terraform fmt -check`, `init -backend=false`, `validate`, `tflint` |
| Infrastructure | `gitleaks` | recherche de secrets |

Dépendances de développement à versions fixées (`requirements-dev.txt`) pour des résultats reproductibles. Un test qui ne trouverait aucun test fait échouer la CI.

### 6.3 Conteneur

Image `python:3.12.16-slim-trixie` à version exacte, utilisateur `cap90` sans privilèges, port 8000, `HEALTHCHECK` sur `/health`, `.dockerignore` présent. Aucune image `latest` : l'image publiée est taguée avec le SHA du commit.

### 6.4 Protection de `main` et gouvernance

Les retours de relecture sont écrits dans la review de la PR, avec des remarques bloquantes (à traiter avant merge) et non bloquantes (à prendre en compte ensuite). Plusieurs remarques de relecture ont déjà été reprises par leurs auteurs : par exemple, le NSG de `snet-data` proposé par Godwin répond à la remarque de Rayan sur la PR des service endpoints (autoriser le 443 depuis `snet-app`).


Règles sur les deux dépôts :

- Pull Request obligatoire, avec une approbation du code owner (fichier `CODEOWNERS`) ; les approbations sont invalidées par un nouveau commit.
- Checks obligatoires : `lint-test`, `docker-build`, `gitleaks` (application) ; `terraform`, `gitleaks` (infrastructure) ; branche à jour avec `main`.
- Force push et suppression de `main` interdits.
- Seul le mode « Squash and merge » est autorisé, et les branches sont supprimées après merge : un commit par PR sur `main`.

Le propriétaire des dépôts garde la possibilité de contourner ces règles pour ses propres PR, qu'il ne peut pas approuver lui-même.

### 6.5 Publication de l'image (déploiement continu)

Le workflow `publish.yml` publie l'image dans l'Azure Container Registry après une CI verte sur `main` (ou à la demande). L'authentification GitHub → Azure se fait par **OIDC** (`azure/login`), sans mot de passe : un identifiant fédéré limite l'accès au dépôt applicatif et à la branche `main`. Le workflow s'ignore tant que le nom de l'ACR n'est pas défini. Le premier essai a échoué (`AADSTS700213`) parce que GitHub envoie un sujet OIDC *immuable* (avec les identifiants numériques du propriétaire et du dépôt) : un second identifiant fédéré a été ajouté avec ce sujet, plus sûr que le nom seul. L'identité est dans l'abonnement de Rayan, l'ACR dans celui de Godwin (même tenant) : `AZURE_SUBSCRIPTION_ID` pointe sur celui de Godwin et le rôle `AcrPush` est attribué par Terraform. L'image `cap90:<sha>` a ensuite été publiée avec succès. Le détail des actions manuelles est dans [`oidc-github-azure.md`](oidc-github-azure.md).

*Captures d'écran à insérer (liste, noms de fichiers et responsables dans [`captures.md`](captures.md)) : figures 1 à 8 (pipelines verts, protection de `main`, PR bloquée, réglages de merge, publication, identifiant fédéré, CODEOWNERS).*

## 7. Sécurité, gouvernance et supervision

*(Maroua. Décisions à intégrer)*

- L'ACR `acrcap90prodfrc` est créé dans le module `security` (sorties `acr_name` et `acr_login_server`), utilisé par Rayan (variable `ACR_NAME` du workflow de publication, rôle `AcrPush` pour la CI) et par Godwin (VM).
- Rôles de l'identité de l'application sur le stockage : `Storage Blob Data Contributor`, `Storage Table Data Contributor` et `Storage Blob Delegator` (liens de partage de 24 h en User Delegation SAS).
- Key Vault `kv-cap90-prod-frc` en RBAC (pas d'*access policies*), pare-feu `Deny` : seuls `snet-app` (service endpoint `Microsoft.KeyVault`, PR #16) et les IP de `deployer_ips` sont autorisés. Le déployeur a `Key Vault Secrets Officer` (écriture du secret), l'application seulement `Key Vault Secrets User` (lecture). La suppression définitive n'est pas protégée (`purge_protection_enabled = false`), volontairement, pour permettre un `destroy` puis un redéploiement. Les journaux d'audit partent vers Log Analytics.
- ACR en SKU Basic, compte admin désactivé : l'application a `AcrPull` et la CI `AcrPush` (variable `acr_push_principal_ids`, identité `id-cap90-github`), sans mot de passe. Limite : l'accès réseau reste public (le SKU Basic n'a pas de réseau privé).
- `SECRET_KEY` générée par Terraform (`random_password`) et stockée dans le Key Vault, jamais dans le code ni dans un `.tfvars`. Elle est aussi présente dans le state, protégé (backend distant, accès restreint).
- Variables à fournir hors Git pour l'apply : `TF_VAR_alert_email`, `TF_VAR_deployer_ips` (sans `/32`, avec l'IP de la personne qui applique, sinon l'écriture du secret échoue) et `TF_VAR_acr_push_principal_ids`.
- Supervision (module `monitoring`) : Log Analytics (quota de 0,5 Go par jour), Application Insights, Action Group par e-mail, test de disponibilité de `/health` toutes les 5 minutes, alertes sur la disponibilité, les requêtes en échec et la latence, budget mensuel et tableau de bord. À vérifier à l'apply : `plan` non lancé au moment de la PR, et la date de début du budget (`2026-11-01`) peut être refusée si l'apply a lieu après novembre.
- La Policy de tags obligatoires est prévue dans une PR séparée.
- `SECRET_KEY` de l'application injectée depuis le Key Vault ; chaîne de connexion Application Insights ; identité managée **user-assigned** (décision de Maroua) ; les rôles Storage sont attribués par le module de Hafsatou à partir de `module.security.app_identity_principal_id`.

## 8. Analyse des coûts

*(Maroua. Éléments déjà connus à intégrer)*

- Calcul : la VM est en Spot (même taille `Standard_F1als_v7`), nettement moins chère qu'une VM à la demande ; elle est aussi la seule option possible avec le quota de l'abonnement étudiant.

- Réseau : la passerelle NAT Standard coûte environ 33 $ par mois, plus son IP publique ; le Load Balancer Standard et son IP publique s'ajoutent. L'`apply` est fait avec la VM, puis un `destroy` est prévu après la correction, pour limiter la consommation du crédit Azure for Students.
- Alternative à étudier : une *outbound rule* sur le Load Balancer donnerait la sortie Internet sans passerelle NAT, pour un coût moindre, avec le risque d'épuisement des ports SNAT.
- Stockage : ZRS (plus cher que LRS), conservé après vérification de sa disponibilité.

## 9. Limites et enseignements tirés

*(Rayan, avec les retours de chacun)*

- **Droits sur l'annuaire Entra ID.** Sur Azure for Students, le compte est propriétaire de l'abonnement mais n'a aucun droit sur l'annuaire du tenant de l'école : `az ad app create` est refusé (*Insufficient privileges*). On ne peut donc pas créer l'application et le service principal habituels pour l'OIDC. **Alternative retenue** : une identité managée user-assigned (`id-cap90-github`) avec un identifiant fédéré GitHub. C'est une ressource Azure ordinaire, qui ne demande que les droits sur l'abonnement, et elle garde le principe d'une authentification sans mot de passe.
- **Protection de branche et dépôts privés.** Sur un compte GitHub gratuit, la protection de branche n'est pas disponible pour un dépôt privé. Les dépôts ont été rendus publics, après vérification qu'aucun secret ne figurait dans les fichiers ni dans l'historique.
- **Actions manuelles hors Terraform** : création du remote state et du groupe `rg-cap90-tfstate` (Godwin), groupe `rg-cap90-ci` et identité `id-cap90-github` (Rayan). Elles sont documentées dans le dépôt (`bootstrap-remote-state.md`, `oidc-github-azure.md`) et isolées des groupes gérés par Terraform pour ne pas être supprimées par un `destroy`.
- **Dépendances entre membres.** Le nom de l'ACR bloque à la fois la publication de l'image et la configuration de la VM ; la PR réseau doit être mergée avant celle du stockage. Un contrat d'interface écrit et mis à jour dès le début a limité les écarts de noms entre l'application et l'infrastructure, mais ces dépendances d'ordre restent à planifier.
- **Contrat d'interface.** Les noms de variables d'environnement de l'application ne correspondaient pas à ceux prévus au départ (`STORAGE_ACCOUNT_NAME` devenu `AZURE_STORAGE_ACCOUNT_NAME`, ajout de `STORAGE_MODE` et `SECRET_KEY`) : le contrat a été aligné sur le code.
- **Points de sécurité applicatifs restant à traiter** : pas de protection CSRF sur les formulaires et pas de cookie de session `Secure` ; le risque est limité (pas de mot de passe) mais à documenter.
- **Function dans le VNet.** Choix de Flex Consumption avec un sous-réseau dédié `snet-func` (délégué à `Microsoft.App/environments`, service endpoint `Microsoft.Storage`) plutôt que d'ouvrir le pare-feu du stockage à une Function hors VNet. Sa disponibilité sur l'abonnement a été vérifiée avant par Godwin avec une Function de test. `snet-func` n'a pas de NSG.
- **Application exposée en HTTP clair.** L'entrée publique est le port 80 du Load Balancer, redirigé vers le port 8000 de la VM, sans TLS ni redirection vers HTTPS. C'est cohérent avec le périmètre du projet, mais un déploiement réel demanderait un certificat et un point d'entrée HTTPS (ou un service frontal dédié).
- **Règles de sortie par défaut.** Seules les règles entrantes sont restreintes par les NSG ; le trafic sortant reste ouvert (accès à l'ACR, à Internet).
- **Éviction réelle de la VM Spot (28/11/2026).** Azure a éteint la VM faute de capacité, sans la supprimer : Godwin l'a relancée avec `az vm start` et l'application a répondu de nouveau. L'alerte de disponibilité du module `monitoring` est faite pour prévenir par e-mail dans ce cas ; la parade est la même commande.
- **Identité de la Function séparée.** Sur la recommandation de Maroua, la Function a sa propre identité managée plutôt que celle de l'application. Pour ne pas lui donner `Blob Delegator` (réservé aux liens de partage de l'application), le module `storage` a une variable distincte `function_principal_ids` qui n'attribue que les rôles Table et Blob Data Contributor ; une identité ne doit pas figurer dans les deux listes (erreur 409).
- **Policy de tags : `modify` plutôt que `deny`.** Un `deny` aurait refusé la création du disque système de la VM (créé sans tags par Azure) et bloqué chaque recréation. L'effet `modify` (héritage des tags du groupe de ressources) ajoute les tags au lieu de refuser, avec une identité par assignation et une remediation task pour l'existant. Les identités ont `Contributor` limité au groupe de ressources, le rôle que liste la définition de la policy.
- **Fournisseur `Microsoft.App` non enregistré.** La Function Flex Consumption s'intègre au VNet par `snet-func`, délégué à `Microsoft.App/environments`. Sur l'abonnement, ce fournisseur n'était pas activé : la création échouait en boucle (`ServiceAssociationLink` dans le journal d'activité) et Terraform abandonnait au bout de 30 minutes. Il faut l'enregistrer une fois (`az provider register --namespace Microsoft.App --wait`) ; c'est un réglage d'abonnement, documenté comme prérequis dans [`bootstrap-remote-state.md`](bootstrap-remote-state.md).
- **Paramètre `AzureWebJobsStorage` ajouté par le provider.** À la création, la ressource Terraform Flex Consumption ajoute d'elle-même un paramètre `AzureWebJobsStorage` avec une chaîne à clé vide (`AccountKey=;`). Le runtime le lit avant nos paramètres d'identité (`AzureWebJobsStorage__*`) et le host plante (erreur 500 au déclenchement). Contournement : Godwin l'a supprimé à la main, et le workflow de déploiement de la Function le supprime avant chaque déploiement s'il est présent (PR #10 de l'application), pour tenir après un `destroy` et un redéploiement. C'est une limite connue du provider, qu'on traite par un filet de sécurité plutôt que par un correctif propre. Côté Terraform, un `ignore_changes` ciblé sur `app_settings["AzureWebJobsStorage"]` (PR #38) empêche Terraform de le remettre lors d'un `apply` ultérieur, mais il ne couvre pas la création : après un `destroy` suivi d'un redéploiement, le paramètre réapparaît une fois et c'est le workflow de déploiement qui le supprime. Les deux mécanismes sont complémentaires.
- **Apply de la Policy de tags par la bonne personne.** Le `plan` de la policy, lancé par Maroua avec `-refresh=false` (son compte n'a pas les droits de lecture sur les données du Key Vault et du stockage), montrait aussi des changements sur les règles IP et sur le rôle `kv_deployer`, dus à l'identité et à l'IP utilisées. L'`apply` doit donc être fait par la personne dont l'IP figure dans `deployer_ips` (Godwin), avec `-var-file=envs/prod.tfvars`, après vérification que le plan ne montre que les 9 ajouts de la policy (3 assignations, 3 rôles, 3 remédiations), sinon avec `-target`.
- **IP du déployeur qui change.** Le Key Vault et le stockage n'acceptent que les sous-réseaux de l'application et les IP de `deployer_ips`. Une IP domestique change : le `plan` échoue alors en `ForbiddenByFirewall` tant que la nouvelle IP n'est pas ajoutée par Azure CLI (plan de gestion, non bloqué par ces pare-feux). Avec une CI ou une machine à IP fixe, le problème disparaîtrait.
- **Plan avec la mauvaise valeur de `owner`.** Un `plan` lancé sans `-var-file=envs/prod.tfvars` proposait 10 modifications (tag `owner` changé partout) ; avec le fichier de variables, aucune modification inattendue. Le `plan` doit toujours utiliser ce fichier.
- **Quota de l'abonnement et VM Spot.** Le quota de calcul à 0 sur la famille de VM choisie n'était visible qu'à l'`apply`. Avec une VM Spot, Azure peut éteindre la VM s'il manque de capacité : l'application est alors indisponible jusqu'à son redémarrage, ce qui est acceptable pour ce projet mais pas pour une production. Une VM à la demande ou un VMSS avec plusieurs instances serait préférable avec un quota normal.
- **Validation réelle.** Les vérifications faites en CI et en local (`terraform validate`, `tflint`, tests) ne remplacent pas un `apply` : la création des tables par l'API ARM et les liens de partage 24 h en User Delegation SAS ne seront confirmés qu'une fois l'infrastructure déployée.

## 10. Annexes

*(Rayan)*

### A. Actions manuelles réalisées sur Azure

| Date | Action | Auteur | Détail |
|---|---|---|---|
| 24/11/2026 | Remote state (groupe, compte de stockage, conteneur) | Godwin | [`bootstrap-remote-state.md`](bootstrap-remote-state.md) |
| 25/11/2026 | Tentative d'application Entra ID (refusée), puis groupe `rg-cap90-ci`, identité `id-cap90-github` et identifiant fédéré | Rayan | [`oidc-github-azure.md`](oidc-github-azure.md) |
| 27/11/2026 | `apply` partiel : LB, NAT et service endpoint Key Vault créés ; création de la VM refusée (quota 0 vCPU), test manuel d'une VM Spot dans un groupe temporaire `rg-test-spot` (supprimé), demande d'augmentation de quota refusée | Godwin | PR #15 et #18 |
| 28/11/2026 | `plan` de Maroua sans `-var-file` (10 modifications dues au tag `owner`), puis `apply` par Godwin avec le fichier de variables : `snet-func`, modules `security` et `monitoring` (20 ressources, 0 modification, 0 suppression) ; relance de la VM Spot évincée (`az vm start`) | Maroua, Godwin | PR #21 et #22 |
| 28/11/2026 | Ajout de l'identifiant fédéré `github-main-immuable` (sujet OIDC immuable) sur `id-cap90-github`, secret `AZURE_SUBSCRIPTION_ID` remplacé par l'abonnement de Godwin, premier `publish` réussi | Rayan | [`oidc-github-azure.md`](oidc-github-azure.md) |
| 01/12/2026 | `apply` de la VM avec l'application (identité de l'app, image `cap90:<sha>` lue depuis l'ACR, `SECRET_KEY` lue dans le Key Vault) : l'application répond sur l'URL publique | Godwin | PR #28 |
| 02/12/2026 | Enregistrement du fournisseur `Microsoft.App` sur l'abonnement, `apply` de la Function Flex (10 ressources), suppression à la main du paramètre `AzureWebJobsStorage` ajouté par le provider, déclenchement manuel du minuteur (202, traces dans Application Insights : « Purge : rien à purger », « Rappels : 0 utilisateur(s) concerné(s) », exécution réussie en environ 1,2 s) | Godwin | PR #34 et #36 |
| 02/12/2026 | Déploiement du code de la Function par la CI (OIDC, rôle `Website Contributor` de `id-cap90-github`), puis ajout dans le workflow d'une étape qui supprime `AzureWebJobsStorage` s'il est présent | Rayan | PR #9 et #10 de l'application |

### B. Usage d'assistants d'intelligence artificielle

**Outils.** Claude Code (Anthropic), utilisé en ligne de commande dans les dépôts de l'équipe. Aucun secret, clé ni identifiant d'abonnement n'a été saisi dans les échanges ; les valeurs sensibles passent par des variables d'environnement ou des secrets GitHub.

**Usage par membre.**

| Membre | Outil | Usage | Validation |
|---|---|---|---|
| Rayan | Claude Code | Analyse des deux dépôts, diagnostic des conflits de la PR #1, protection de `main`, CODEOWNERS, squash seul, workflows CI (ruff, pytest, build Docker, gitleaks, terraform, actionlint), publication de l'image et déploiement de la Function par OIDC, relecture technique des PR des autres membres, contrat d'interface, rapport, captures | Relu par Rayan ; actions Azure et GitHub (secrets, variables, identifiant fédéré, protections, merges) exécutées après accord explicite |
| Godwin | Claude Code (mention dans la PR #39) | *(à compléter : réseau, VM, Function, diagnostic des erreurs d'apply)* | *(à compléter)* |
| Hafsatou | *(à compléter)* | *(application, stockage, Function)* | *(à compléter)* |
| Maroua | *(à compléter)* | *(sécurité, supervision, policy)* | *(à compléter)* |

**Garde-fous.** Les PR passent par une review humaine (1 approbation, code owner obligatoire, CI verte requise, squash seul). Les remarques de relecture sont écrites dans les reviews, avec la distinction bloquant / non bloquant. Les changements d'infrastructure passent par un `terraform plan` collé dans la PR avant l'`apply`, fait à la main par un membre de l'équipe.

**Limites constatées.**

- L'assistant a commis des erreurs corrigées en revue : noms de sorties erronés dans le contrat (`snet_*_id` au lieu de `subnet_*_id`), fusion qui avait pris la mauvaise version d'un fichier, remarque de relecture mal attribuée dans une PR, commentaire de PR contenant des caractères d'échappement.
- Il ne voit pas les abonnements des autres membres : l'état réel d'Azure (ACR, Function, quotas) n'a été confirmé que par les membres qui y ont accès.
- Certaines affirmations techniques (sujet OIDC, quota des VM, comportement du provider Flex Consumption) n'ont été confirmées qu'après essai réel : des erreurs d'apply et de connexion ont servi de contrôle.

**Traces dans l'historique.** Huit commits (4 de l'application, 4 de l'infrastructure) portent un trailer `Co-Authored-By: Claude`, créés avant que l'équipe décide de ne plus en mettre. L'historique partagé n'a pas été réécrit. Le message de squash de la PR #39 contient aussi une mention « Generated with Claude Code ».

**Propriété intellectuelle et responsabilité.** Le code et la documentation sont validés et assumés par l'équipe. Les textes générés ont été relus et corrigés avant intégration.
