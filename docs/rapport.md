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

*(Godwin. Éléments déjà en place, à rédiger)*

- VM Ubuntu 24.04 Gen2 `Standard_F1als_v7` (la série B est bloquée sur Azure for Students), disque NVMe, sans IP publique, dans `snet-app` et membre du pool du Load Balancer.
- Pas de port 22 : clé SSH générée par Terraform (`tls_private_key`), accès d'urgence par la console série (boot diagnostics). La clé privée n'est que dans le state (backend distant protégé), jamais dans Git.
- Identité managée **user-assigned** de l'application (module `security` de Maroua) : elle porte `AcrPull`, `Key Vault Secrets User` et les rôles Storage, sans mot de passe.
- Démarrage de la VM : `cloud-init` installe Docker et Azure CLI, puis un script se connecte avec l'identité, se connecte à l'ACR, lit `secret-key` dans le Key Vault (avec réessais, car la propagation des rôles RBAC peut prendre quelques minutes) et lance `cap90:<sha>` en passant `SECRET_KEY` par variable d'environnement, jamais écrite sur disque. Au départ, un nginx de test avec `/health` a servi à valider toute la chaîne avant l'image Cap90.
- Version déployée : variable `app_image_tag` (sha publié par la CI) ; la changer recrée la VM. Limites : Azure CLI est installé au démarrage sans version figée, et le secret est lisible par root sur la VM (`docker inspect`).
- **Function (minuteur nocturne).** `func-cap90-prod-frc`, plan Flex Consumption, Python 3.12, intégrée au VNet par `snet-func` (blob par le private endpoint, tables par le service endpoint, sortie par la NAT). Identité managée séparée `id-cap90-prod-frc-func`, stockage d'exécution accédé sans clé (`managedidentity`, `Storage Blob Data Owner`). Son code est déployé par la CI (`deploy-function.yml`, OIDC, rôle `Website Contributor` pour `id-cap90-github`). Limites : le stockage d'exécution n'a pas de règles réseau et garde l'accès par clé activé côté compte (le provider en a besoin), et `maximum_instance_count = 40` est large pour un minuteur quotidien.
- **Quota et VM Spot.** L'`apply` a créé le LB, la NAT et le service endpoint, mais pas la VM : l'abonnement Azure for Students a un quota de 0 vCPU sur la famille `Falsv7` (francecentral), la demande d'augmentation a été refusée automatiquement et les autres tailles sont soit sans quota, soit bloquées (`NotAvailableForSubscription`). Le plan ne détectait pas ce quota. Solution retenue (PR #18) : une VM **Spot** de même taille, qui consomme le quota *low-priority* (3 vCPU). Paramètres : `eviction_policy = "Deallocate"` (éviction = VM éteinte, pas supprimée, redémarrage par `az vm start`) et `max_bid_price = -1` (jamais plus que le prix normal).
- **Validation de la chaîne réseau (27/11/2026).** Après l'`apply` de la VM Spot, `http://cap90-prod-frc.francecentral.cloudapp.azure.com` répond 200 sur `/` (page nginx de test) et sur `/health` (sonde du Load Balancer). Cela valide de bout en bout Internet → IP publique → Load Balancer (80 → 8000) → NSG → VM sans IP publique, ainsi que la sortie par la passerelle NAT (installation de Docker et téléchargement de l'image nginx au démarrage). Le port 8000 n'est pas joignable directement sur le nom DNS : seul le port 80 du Load Balancer est exposé. L'image Cap90 de l'ACR remplacera nginx une fois l'identité et l'ACR de Maroua mergés.

## 5. Conception du réseau

*(Godwin. Décisions à intégrer)*

- Service endpoints et network policies sur `snet-data` : ajoutés dans la PR réseau de Godwin, qui **doit être mergée avant** celle du stockage, sinon l'`apply` du stockage échoue.
- Le NSG de `snet-data` protège les deux private endpoints (Blob et Table).
- **NSG `nsg-app` (sur `snet-app`)** : seul le port de l'application (8000, variable `app_port`) est ouvert depuis Internet. Aucun port SSH n'est ouvert ; les sondes du Load Balancer passent par la règle par défaut `AllowAzureLoadBalancerInBound`.
- **NSG `nsg-data` (sur `snet-data`)** : seul le port 443 est autorisé, et uniquement depuis `snet-app` (`10.0.1.0/24`). Une règle `Deny-VNet-Inbound` en priorité 4000 passe avant la règle par défaut `AllowVnetInBound` (65000) ; sans elle, tout le VNet pourrait joindre `snet-data`.
- **Entrée publique** : une IP publique Standard statique (nom DNS `cap90-prod-frc.francecentral.cloudapp.azure.com`) et un Load Balancer Standard. La règle `rule-http-80` envoie le port 80 public vers le port 8000 de la VM ; la sonde `probe-health` interroge `GET /health` sur le port 8000 et le LB n'envoie du trafic qu'aux VM qui répondent. Le Load Balancer et l'IP ne sont appliqués qu'avec la VM, pour ne pas payer sans backend.
- **Sortie Internet** : la VM n'a pas d'IP publique. Elle sort (installation de Docker, image de l'ACR) par une passerelle NAT Standard associée à `snet-app` uniquement ; `snet-data` n'en a pas besoin (private endpoints). La règle du LB désactive donc son propre SNAT sortant (`disable_outbound_snat = true`) : le Load Balancer et la NAT forment un ensemble qui doit être appliqué ensemble, sans quoi la VM n'a aucune sortie.
- **Administration de la VM sans SSH** : à préciser par Godwin (`az vm run-command`, console série ou Azure Bastion, ce dernier étant payant).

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
