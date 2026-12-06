# Captures d'écran du rapport

Chaque image se dépose dans `docs/captures/` (PNG) sous le nom indiqué, et se référence dans le rapport par « Figure N ».

Avant de capturer :
- masquer (flouter) les identifiants d'abonnement, de tenant et de client ;
- ne jamais afficher la valeur d'un secret (le Key Vault montre le nom du secret, pas sa valeur) ;
- cadrer sur l'élément utile, avec l'URL ou le titre de la page visible.

Statut : ☐ à faire, ☑ fait.

## Section 6 : ingénierie cloud native (Rayan)

| Fig. | Fichier | Où | À montrer | Légende | Statut |
|---|---|---|---|---|---|
| 1 | `01-ci-app-verte.png` | GitHub, dépôt application, Actions | Un run « CI Application » vert, avec `lint-test`, `docker-build`, `gitleaks` | CI de l'application : lint, tests, build Docker et recherche de secrets | ☑ |
| 2 | `02-ci-infra-verte.png` | GitHub, dépôt infrastructure, Actions | Un run « CI Infrastructure » vert (`terraform`, `gitleaks`) | CI de l'infrastructure : fmt, validate, tflint | ☑ |
| 3 | `03a-protection-main.png`, `03b-protection-checks.png`, `03c-protection-force-push.png` | Settings > Branches (ou Rules) | PR requise, 1 approbation, review des code owners, checks requis, pas de force push | Protection de la branche `main` | ☑ |
| 4 | `04-pr-bloquee.png` | Une PR ouverte non approuvée | Le bloc « Merging is blocked » (review et checks requis) | PR bloquée tant que la review n'est pas faite | ☑ |
| 5 | `05-reglages-merge.png` | Settings > General > Pull Requests | Seul « Allow squash merging » coché, suppression automatique des branches | Merge en squash uniquement | ☑ |
| 6 | `06-publish-vert.png` | Actions, « Publication de l'image » | Le run réussi du 28/11, tous les steps verts | Publication de l'image dans l'ACR par OIDC | ☑ |
| 7 | `07-identifiant-federe.png` | Portail Azure, `id-cap90-github`, Federated credentials | `github-main` et `github-main-immuable`, sujets partiellement floutés | Identifiants fédérés GitHub vers Azure | ☑ |
| 8 | `08-codeowners.png` | GitHub, `.github/CODEOWNERS` | Le fichier `* @FOGUERAYAN` | Propriétaire du code | ☑ |

## Sections 4 et 5 : calcul et réseau (Godwin)

| Fig. | Fichier | À montrer | Légende | Statut |
|---|---|---|---|---|
| 9 | `09-app-azure.png` | Navigateur sur l'URL Azure, page « Bienvenue à Lille », URL visible | Cap90 en ligne derrière le Load Balancer | ☑ |
| 10 | `10-health.png` | `/health` dans le navigateur : `{"status":"ok"}` | Sonde de santé | ☑ |
| 11 | `11-groupe-ressources.png`, `11b-…`, `11c-…`, `11d-groupe-ressources.png` | Portail, `rg-cap90-prod-frc`, liste des ressources (4 parties) | Ressources déployées par Terraform | ☑ |
| 12 | `12-load-balancer.png`, `12b-load-balancer-sante.png` | Load Balancer : règle `rule-http-80` (TCP 80 vers 8000), pool `bepool-app`, sonde `probe-health` ; état d'intégrité « 100 % des instances sont saines » | Load Balancer : règle 80 vers 8000 et sonde | ☑ |
| 13 | `13-nsg.png`, `13b-nsg-data.png` | `nsg-app` (8000 depuis Internet) et `nsg-data` (443 depuis snet-app et snet-func, puis `Deny-VNet-Inbound`) : règles entrantes | Règles NSG | ☑ |
| 14 | `14-vm.png`, `14b-vm-spot.png` | `vm-cap90-prod-frc` : en cours d'exécution, pas d'IP publique ; Spot activé, éviction Deallocate | VM Spot sans IP publique | ☑ |
| 15 | `15-function.png`, `15b-function-taches.png` | `func-cap90-prod-frc` : en exécution, plan Consommation flexible ; `taches_nocturnes` (minuteur, activée) | Function des tâches nocturnes | ☑ |

## Sections 3 et 7 : stockage et sécurité (Hafsatou, Maroua)

| Fig. | Fichier | À montrer | Légende | Statut |
|---|---|---|---|---|
| 16 | `16-stockage-reseau.png` | `stcap90prodfrc`, Networking : « Selected networks », sous-réseaux et IP autorisés | Pare-feu du stockage fermé par défaut | ☑ |
| 17 | `17-stockage-contenu.png` | Conteneurs (les tables ne sont pas lisibles en lecture seule) | Conteneurs et tables | ☑ |
| 18 | `18-private-endpoint.png` | Private endpoint `blob` dans `snet-data` (état Approved) | Private endpoint du stockage | ☑ |
| 19 | `19-keyvault.png`, `19b-keyvault-reseau.png` | Key Vault : modèle RBAC, réseau restreint, secret `secret-key` listé sans sa valeur | Key Vault en RBAC | ☑ |
| 20 | `20-acr.png` | ACR `acrcap90prodfrc`, Repositories, `cap90` avec le tag sha, compte admin désactivé | Image publiée dans l'ACR | ☑ |
| 21 | `21-roles.png` | Rôles de l'identité de l'app (AcrPull, Key Vault Secrets User, rôles Storage) | Attributions de rôles RBAC | ☑ |
| 22 | `22-policy.png`, `22b-policy-ressources.png` | Policy de tags : conformité, après l'apply de la PR de la policy | Héritage des tags obligatoires | ☑ |

## Supervision et coûts (Maroua)

| Fig. | Fichier | À montrer | Légende | Statut |
|---|---|---|---|---|
| 23 | `23-appinsights.png` | Application Insights : requêtes visibles | Requêtes de l'application | ☑ |
| 24 | `24-alertes.png` | Les 3 alertes et le test de disponibilité | Alertes et test de `/health` | ☑ |
| 25 | `25-dashboard.png` | Tableau de bord « Cap90 - Supervision » | Tableau de bord | ☑ |
| 26 | `26-budget.png`, `26b-cost-analysis.png` | Budget et coûts du groupe de ressources | Budget | ☑ |
| 27 | `27-eviction-spot.png` | Journal d'activité ou e-mail d'alerte lors d'une éviction de la VM Spot, si elle se reproduit | Éviction de la VM Spot et relance | ☐ |

## Application (Hafsatou)

| Fig. | Fichier | À montrer | Légende | Statut |
|---|---|---|---|---|
| 28 | `28-profil.png` | Écran Profil | Profil | ☐ |
| 29 | `29-demarches.png` | Écran Mes démarches | Mes démarches | ☐ |
| 30 | `30-coffre.png` | Écran Coffre-fort | Coffre-fort | ☐ |
