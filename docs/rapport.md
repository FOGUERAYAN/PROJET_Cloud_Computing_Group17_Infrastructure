<p align="left"><img src="images/logo-junia.png" alt="JUNIA, Grande école d'ingénieurs" width="280"></p>

# Rapport de rendu – Projet Cloud Computing : Cap90

**Déploiement d'une application sur Microsoft Azure avec Terraform et GitHub Actions**

| Membre | Rôle | Sections rédigées |
|---|---|---|
| Godwin Walter DOSSA | P1 : Réseau & calcul | 4, 5 |
| Maroua HIMMICH | P2 : Sécurité, gouvernance, supervision | 7, 8 |
| Amadou DOUSSA HAFSATOU | P3 : Application & stockage | 1, 3 |
| Rayan Junior FOGUE | P4 : Git, CI/CD & rapport | 2, 6, 9, 10 |

| Information | Valeur |
|---|---|
| Cours | Cloud Computing, JUNIA ISEN |
| Équipe | Équipe 17 |
| Dépôt application | https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17 |
| Dépôt infrastructure | https://github.com/FOGUERAYAN/PROJET_Cloud_Computing_Group17_Infrastructure |
| URL publique de l'application | http://cap90-prod-frc.francecentral.cloudapp.azure.com (la VM n'est démarrée que pour les démonstrations) |
| Date de rendu | 7 décembre 2026 |

## 1. Contexte et objectifs

*(Hafsatou)*

### 1.1 Présentation de l'application

Cap90 est une application web qui accompagne les personnes nouvellement arrivées dans la Métropole Européenne de Lille pendant leurs 90 premiers jours. Ces trois premiers mois concentrent des démarches administratives nombreuses et liées entre elles, comme la validation du visa, l'inscription à la sécurité sociale, l'ouverture d'un compte bancaire, la demande d'aide au logement ou la déclaration d'un médecin traitant. Ces démarches sont soumises à des délais stricts, dans un contexte souvent marqué par la barrière de la langue et l'isolement.

À l'inscription, la personne répond à cinq questions : son statut, sa commune, sa date d'arrivée, sa langue maternelle et ses centres d'intérêt. À partir de ces réponses, l'application construit un rétroplanning daté et personnalisé des démarches, puis oriente la personne vers des ressources locales.

L'application s'organise en plusieurs volets :

- **Mes démarches** : un rétroplanning daté, groupé par urgence, avec les pièces à préparer et un bloc indiquant où se rendre.
- **Lille** : les lieux utiles (CPAM, CAF, CROUS), les sites fiables pour se loger avec une fiche anti-arnaques, et une partie découverte de la ville.
- **Entraide** : l'agenda de la semaine des distributions alimentaires et les possibilités de bénévolat.
- **Travailler** : une jauge des 964 heures de travail annuelles autorisées pour les étudiants étrangers, et des fiches sur les droits.
- **Coffre-fort** : le dépôt de justificatifs et la génération d'un lien de partage valable 24 heures.
- **Notifications** : un récapitulatif des échéances proches et des actions à mener.

### 1.2 Utilisateurs et cas d'usage

L'application s'adresse aux personnes qui s'installent dans la métropole lilloise : étudiants internationaux, salariés expatriés et personnes réfugiées. Le choix de se concentrer sur un territoire précis permet de proposer des informations concrètes et vérifiées plutôt que des indications générales.

### 1.3 Originalité

Des services publics existent déjà, mais ils se limitent le plus souvent à de l'information. L'apport de Cap90 est de réunir en un seul endroit un planning daté des démarches, les ressources locales lilloises et l'entraide entre habitants, pour accompagner la personne de son arrivée jusqu'à son installation.

### 1.4 Objectifs du projet

Le contenu de l'application n'est pas le cœur de l'évaluation. L'objectif est de concevoir, déployer et exploiter une solution cohérente sur un cloud public en appliquant les notions du cours. Les objectifs visés sont les suivants :

| Objectif | Comment il est atteint | Section |
|---|---|---|
| Infrastructure entièrement déclarée en code | Terraform, modules par domaine, état distant verrouillé | 6 |
| Application accessible publiquement | Load Balancer et IP publique devant la machine virtuelle | 5 |
| Sécurité par défaut | Identité managée, Key Vault, accès au moindre privilège | 7 |
| Déploiement reproductible | Pipelines et README permettant de tout redéployer depuis zéro | 6, 10 |
| Observabilité | Log Analytics, Application Insights, alertes et tableau de bord | 7 |

Le présent document détaille la conception du stockage (section 3), qui soutient directement les volets coffre-fort, photos et données structurées de l'application.

### 1.5 Périmètre

Le projet se concentre sur la mise en place d'une architecture cloud complète et cohérente autour d'une application fonctionnelle, plutôt que sur la richesse de l'application elle-même.

Inclus dans le périmètre :

- Une application web fonctionnelle, déployée sur Azure et accessible par une URL publique, avec l'ensemble des volets décrits plus haut.
- Une infrastructure entièrement décrite en Terraform : réseau, calcul, stockage, sécurité et supervision.
- Un pipeline d'intégration continue et la publication de l'image applicative.
- Un coffre-fort de justificatifs avec partage temporaire sécurisé, et une fonction planifiée pour les traitements de fond.
- Un environnement de production unique, dans une seule région (France Central) et un seul abonnement.

Volontairement exclu :

- L'authentification par compte avec mot de passe : l'utilisateur est identifié par un simple pseudonyme conservé en session. Ce choix évite de stocker des identifiants sensibles et d'alourdir la gestion des données personnelles, pour un contenu applicatif qui n'est pas l'objet de l'évaluation.
- L'envoi réel de notifications par e-mail : les rappels sont écrits dans les journaux, l'envoi d'e-mails étant prévu comme évolution, faute de service de messagerie disponible sur l'abonnement étudiant.
- Le module d'annonces de dons côté interface : seule la logique de cycle de vie et de purge est en place, prête pour une version ultérieure.
- La récupération en temps réel de données externes (offres d'emploi, horaires des services), remplacée par des informations vérifiées et mises à jour manuellement.
- Pour la démonstration, le coffre-fort n'est utilisé qu'avec de faux documents, afin de ne manipuler aucune donnée d'identité réelle.

## 2. Vue d'ensemble de l'architecture

*(Rayan, avec l'aide de toute l'équipe)*

### 2.1 Diagramme global

![Schéma d'architecture global : utilisateur, Load Balancer, VNet et sous-réseaux, VM, Function, stockage, Key Vault, ACR, supervision](diagrams/schema-reseau.png)

*Figure 2.1 – schéma d'architecture global (source modifiable : [`diagrams/schema-reseau.drawio`](diagrams/schema-reseau.drawio)). Le détail des flux d'une requête est dans la figure de la section 5.5.*

### 2.2 Description des composants

| Composant | Service Azure | Rôle | Module Terraform |
|---|---|---|---|
| Point d'entrée | Load Balancer Standard + IP publique statique | Reçoit le port 80 et l'envoie vers le port 8000 de la VM ; la sonde `GET /health` ne laisse passer que les instances saines | `network` |
| Sortie Internet | NAT Gateway | Sortie de la VM et de la Function (Docker, ACR, Application Insights) sans IP publique | `network` |
| Application web | VM Linux Spot (Docker) | Exécute le conteneur Cap90 (Flask + Gunicorn, port 8000) | `compute` |
| Traitement asynchrone | Azure Function (Flex Consumption) | Minuteur nocturne : purge des annonces expirées, rappels des démarches | `compute` |
| Stockage objet | Blob Storage (ZRS) | Conteneurs `coffre`, `annonces-photos`, `medias-lille` | `storage` |
| Stockage structuré | Table Storage | Tables `profils`, `etapes`, `annonces`, `heures` | `storage` |
| Registre d'images | Azure Container Registry (Basic) | Images `cap90:<sha du commit>` | `security` |
| Secrets | Azure Key Vault (RBAC) | Secret `secret-key` (`SECRET_KEY` de l'application) | `security` |
| Identités | Identités managées user-assigned (application, Function, CI) | Authentification sans mot de passe | `security`, `compute` |
| Gouvernance | Azure Policy | Héritage des tags `owner`, `project`, `environment` | racine (`policy.tf`) |
| Supervision | Log Analytics, Application Insights, alertes, budget, tableau de bord | Disponibilité, erreurs, latence, coûts | `monitoring` |

L'ACR est dans le module `security` (et non `compute`). Il n'y a pas de Queue Storage : les messages asynchrones n'étaient pas nécessaires, la Function est déclenchée par un minuteur.

![Ressources du groupe rg-cap90-prod-frc (1/4)](captures/11-groupe-ressources.png)

![Ressources du groupe rg-cap90-prod-frc (2/4)](captures/11b-groupe-ressources.png)

![Ressources du groupe rg-cap90-prod-frc (3/4)](captures/11c-groupe-ressources.png)

![Ressources du groupe rg-cap90-prod-frc (4/4)](captures/11d-groupe-ressources.png)

*Figure 11 – ressources déployées par Terraform dans le groupe `rg-cap90-prod-frc` (portail Azure, en quatre parties).*

### 2.3 Fonctionnement général

Un utilisateur ouvre l'application par son nom DNS public. La requête HTTP arrive sur le Load Balancer (port 80), qui la transmet au port 8000 de la VM si la sonde `/health` la voit saine. Le conteneur Cap90 répond et, pour les données, obtient un jeton avec son identité managée : il lit et écrit les blobs (coffre-fort, photos) par le private endpoint du stockage et les tables (profils, démarches, annonces, heures) par le service endpoint, sans clé ni mot de passe. La clé de signature des sessions (`SECRET_KEY`) a été lue une seule fois dans le Key Vault au démarrage de la VM et reste en mémoire.

Chaque nuit à 03:00 UTC, la Function purge les annonces de plus de 30 jours (et leurs photos) et journalise les rappels des démarches proches ou en retard. Elle utilise sa propre identité et passe par `snet-func`.

Côté livraison, la CI de l'application construit l'image et la publie dans l'ACR par OIDC ; la VM la récupère au démarrage avec son identité. L'infrastructure est décrite en Terraform, avec un état distant dans un compte de stockage à part.

### 2.4 Options envisagées et choix retenus

| Décision | Options envisagées | Choix | Justification |
|---|---|---|---|
| Hébergement de l'application | VM / VMSS / App Service / Container Apps / AKS | VM Linux en Spot | Contrôle du démarrage (ACR, Key Vault, identité), placement naturel dans le VNet derrière le Load Balancer, coût le plus bas ; imposée en Spot par le quota (section 4.2) |
| Traitement en arrière-plan | Function / WebJob / 2e VM | Function Flex Consumption | Ne coûte rien entre deux exécutions et s'intègre au VNet pour joindre le stockage fermé à Internet |
| Données structurées | Table Storage / Cosmos DB / Azure SQL | Table Storage | Données simples (profils, démarches, annonces), même compte que les blobs, accès par identité, coût négligeable ; Cosmos DB et Azure SQL ajoutent coût et complexité sans besoin de requêtes relationnelles |
| Point d'entrée | Load Balancer / Application Gateway / Front Door | Load Balancer Standard | Couche 4, simple, peu coûteux et suffisant pour une VM ; Application Gateway ou Front Door apporteraient HTTPS et pare-feu applicatif mais coûtent plus et dépassent le périmètre (limite assumée en section 9) |
| Sortie Internet | IP publique sur la VM / règle de sortie du LB / NAT Gateway | NAT Gateway | La VM reste sans IP publique ; environ 33 $ par mois, premier poste de coût (section 8) |
| Authentification aux services | Clés d'accès / secrets / identités managées | Identités managées + RBAC | Aucun mot de passe à stocker ni à renouveler |

### 2.5 Correspondance avec les exigences du sujet

| Exigence du sujet | Réalisation dans le projet | Statut |
|---|---|---|
| 2 solutions de stockage | Blob Storage (3 conteneurs) et Table Storage (4 tables), section 3 | ☑ |
| 2 composants de calcul différents | VM Spot (IaaS) et Function Flex Consumption (serverless), section 4 | ☑ |
| VNet + 2 subnets + NSG + point d'entrée public | VNet `10.0.0.0/16`, 3 sous-réseaux (`snet-app`, `snet-data`, `snet-func`), NSG sur app et data, Load Balancer Standard, section 5 | ☑ |
| Managed Identity + Key Vault + RBAC | Identités user-assigned (application, Function), Key Vault en RBAC, rôles au moindre privilège, section 7 | ☑ |
| Policy Assignment | 3 assignations `Inherit a tag from the resource group if missing` (effet `modify`), appliquées, section 7.5 | ☑ |
| Tags `owner` / `project` / `environment` | Définis dans `local.tags` et hérités par la policy, section 7.4 | ☑ |
| ≥ 3 alertes + dashboard | 3 alertes de métrique, budget à 2 seuils et tableau de bord (la télémétrie envoyée par le code de l'application reste à confirmer, section 7.9) | ☑ |
| Remote state + locking | Compte `sttfstatecap90gd`, conteneur `tfstate`, verrouillage par bail du blob (section 6.7) | ☑ |
| CI application + CI infrastructure, `main` protégée | Deux pipelines, protection de `main` sur les deux dépôts (section 6) | ☑ |

## 3. Conception du stockage

*(Hafsatou)*

### 3.1 Besoins de l'application

L'application manipule trois natures de données, aux usages différents :

- **Des fichiers sensibles** : les justificatifs déposés dans le coffre-fort (passeport, bail, attestations), au format PDF, JPG ou PNG, limités à 10 Mo. Le volume est faible, de l'ordre de quelques fichiers par utilisateur, et ces fichiers sont déposés une fois puis rarement reconsultés.
- **Des images** : les photos des lieux de la ville, servies dans les pages (environ 1,3 Mo au total en WebP), consultées fréquemment ; et les photos des annonces de dons, consultées modérément et supprimées au bout de 30 jours.
- **Des données structurées** : les profils, les étapes du rétroplanning, les annonces et les heures de travail. Ce sont de petits enregistrements, lus et écrits fréquemment, interrogés par clé.

Le volume global reste modeste, à l'échelle d'un projet étudiant. C'est la fréquence d'accès qui varie fortement d'une donnée à l'autre, ce qui oriente les choix de niveaux d'accès et de cycle de vie.

### 3.2 Solutions de stockage retenues

Deux solutions complémentaires sont utilisées, au sein d'un même compte de stockage StorageV2 (`stcap90prodfrc`), en région France Central.

| Service | Type | Données stockées | Niveau d'accès | Réplication |
|---|---|---|---|---|
| Blob (conteneur `coffre`) | Objet | Justificatifs des utilisateurs, un préfixe par utilisateur | Privé, Hot puis Cool | ZRS |
| Blob (conteneur `annonces-photos`) | Objet | Photos des annonces de dons | Privé, Hot | ZRS |
| Blob (conteneur `medias-lille`) | Objet | Photos des lieux de la ville | Privé, Hot | ZRS |
| Table | Table | `profils`, `etapes`, `annonces`, `heures` | Privé | ZRS |

Le stockage objet (Blob) convient aux fichiers et aux images. Le stockage Table, une base NoSQL clé-valeur, convient aux données structurées et simples de l'application. Table Storage a été préféré à une base relationnelle ou à Cosmos DB pour son coût très faible et sa simplicité, suffisants pour le volume visé. Le stockage fichier, bloc et file d'attente n'a pas été retenu : une file d'attente constituerait une évolution possible pour découpler le dépôt d'une annonce du traitement de sa photo.

![Conteneurs du compte de stockage](captures/17-stockage-contenu.png)

*Figure 17 – conteneurs du compte `stcap90prodfrc` : `annonces-photos`, `coffre` et `medias-lille`, tous en accès anonyme « Private » (le conteneur `$logs` est créé par Azure). La liste des tables n'est pas lisible depuis un compte en lecture seule.*

### 3.3 Niveaux d'accès (Hot / Cool / Cold / Archive)

Les conteneurs sont créés au niveau Hot, adapté aux données consultées fréquemment : c'est le cas des tables et des photos des lieux, lues à chaque visite.

Le conteneur du coffre-fort fait exception. Un justificatif est déposé une fois puis rarement relu. Il passe donc automatiquement au niveau Cool après 90 jours sans accès, moins coûteux pour des données peu sollicitées. Ce passage repose sur le suivi du dernier accès, activé sur le compte de stockage.

Les niveaux Cold et Archive n'ont pas été retenus : un justificatif doit pouvoir être récupéré immédiatement par l'utilisateur, alors que le niveau Archive impose un délai de réhydratation de plusieurs heures, incompatible avec cet usage.

### 3.4 Règles de cycle de vie

| Règle | Filtre (préfixe) | Action | Délai | Justification |
|---|---|---|---|---|
| `move-to-cool` | `coffre/` | Hot vers Cool | 90 jours sans accès | Réduire le coût des justificatifs peu consultés |
| `delete-annonces` | `annonces-photos/` | Suppression | 30 jours après création | Les annonces expirent à J+30 : on garde des offres fraîches et on libère l'espace |

Les règles de cycle de vie ne s'appliquent qu'aux Blobs. La suppression des entrées correspondantes dans la table des annonces est assurée par une fonction planifiée (voir la section 6), ce qui évite de laisser des données orphelines.

Aucune règle d'archivage ni de suppression automatique n'a été appliquée au coffre-fort : la conservation des justificatifs relève du choix de l'utilisateur, qui peut supprimer ses données à tout moment.

### 3.5 Choix de réplication

| Option | Copies / zones | Coût relatif | Retenue ? | Justification |
|---|---|---|---|---|
| LRS | 3 copies, 1 datacenter | € | Non | Ne protège pas contre la panne d'un datacenter |
| ZRS | 3 zones de disponibilité | €€ | Oui | Protège contre la panne d'un datacenter, données en France, coût raisonnable |
| GRS | LRS + région secondaire | €€€ | Non | Protection maximale mais coût plus élevé ; envisagée comme évolution |

La réplication ZRS a été retenue. Elle répartit les copies sur trois zones de disponibilité de la région France Central, ce qui protège contre la panne d'un centre de données tout en conservant les données en France. Sa disponibilité a été vérifiée sur l'abonnement Azure for Students utilisé.

La réplication GRS a été envisagée pour les justificatifs, les plus critiques : comme la région jumelée de France Central est France South, elle garderait elle aussi les données sur le territoire français. Elle n'a pas été retenue pour cette première version en raison de son coût, mais constitue une évolution pertinente.

### 3.6 Sécurisation de l'accès aux données

L'accès au stockage combine plusieurs mesures :

- **Authentification sans clé** : l'application et la fonction planifiée se connectent au stockage avec une identité managée, via `DefaultAzureCredential`. Aucune clé de compte n'est présente dans le code ni dans la configuration.
- **Accès public désactivé** : aucun blob n'est accessible de façon anonyme. Le conteneur `medias-lille` lui-même est privé, et les images sont servies par une route de l'application qui vérifie les droits.
- **Chiffrement** : les données sont chiffrées au repos par défaut (AES 256) et en transit, avec HTTPS obligatoire et TLS 1.2 au minimum.
- **Restriction réseau** : les règles du compte refusent tout accès par défaut et n'autorisent que les sous-réseaux de l'application, des données et de la fonction, ainsi que les adresses IP des déployeurs. Un private endpoint place le point d'accès Blob dans le sous-réseau des données, avec une zone DNS privée associée au réseau virtuel.
- **Contrôle d'accès au moindre privilège** : l'identité de l'application reçoit uniquement les rôles Storage Blob Data Contributor, Storage Table Data Contributor et Storage Blob Delegator, limités à ce compte. L'identité de la fonction planifiée reçoit seulement les deux rôles de données, sans le Blob Delegator dont elle n'a pas besoin.
- **Partage sécurisé** : le lien de partage de 24 heures du coffre-fort est une User Delegation SAS, signée grâce à l'identité managée et non à une clé de compte. Il donne un accès en lecture seule à un seul fichier, pour une durée limitée.

![Réseau du compte de stockage : accès depuis les réseaux sélectionnés](captures/16-stockage-reseau.png)

*Figure 16 – restriction réseau du compte de stockage : accès public activé uniquement depuis les réseaux sélectionnés (3 réseaux virtuels, 1 adresse IP, 1 exception).*

![Private endpoint du stockage](captures/18-private-endpoint.png)

*Figure 18 – private endpoint `pe-stcap90prodfrc-blob` du compte de stockage, connexion approuvée.*

## 4. Conception du calcul

*(Godwin)*

### 4.1 Composants de calcul

| Composant | Service / SKU | Modèle | Fonction |
|---|---|---|---|
| Application web | VM Linux Standard F1als v7 en Spot (Ubuntu 24.04) | IaaS | Fait tourner le conteneur Cap90 (Flask + Gunicorn, port 8000), derrière le Load Balancer |
| Traitement asynchrone | Azure Function, plan Flex Consumption (FC1), Python 3.12 | Serverless | Minuteur nocturne : purge des annonces expirées et rappels aux utilisateurs |

![VM vm-cap90-prod-frc en cours d'exécution, sans IP publique](captures/14-vm.png)

![VM Spot : éviction Deallocate](captures/14b-vm-spot.png)

*Figure 14 – VM `vm-cap90-prod-frc` : en cours d'exécution, sans IP publique sur la carte réseau principale (la seule adresse associée est celle de la passerelle NAT, pour la sortie), puis réglages Spot avec la politique d'éviction `Deallocate`.*

![Function func-cap90-prod-frc en exécution](captures/15-function.png)

![Fonction taches_nocturnes activée](captures/15b-function-taches.png)

*Figure 15 – Function `func-cap90-prod-frc` (plan Flex Consumption, en exécution) et fonction `taches_nocturnes` (minuteur, activée).*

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

![Règles du NSG nsg-app](captures/13-nsg.png)

![Règles du NSG nsg-data](captures/13b-nsg-data.png)

*Figure 13 – règles entrantes de `nsg-app` (port 8000 depuis Internet) et de `nsg-data` (443 depuis `snet-app` et `snet-func`, puis `Deny-VNet-Inbound`).*

### 5.4 Point d'entrée public

| Élément du Load Balancer | Configuration |
|---|---|
| SKU | Standard (Load Balancer et IP publique) |
| Frontend IP | IP publique statique `pip-lb-cap90-prod-frc`, nom DNS `cap90-prod-frc.francecentral.cloudapp.azure.com` |
| Backend pool | `bepool-app` : carte réseau de la VM dans snet-app |
| Sonde de santé | `probe-health` : HTTP GET /health sur le port 8000, toutes les 15 s |
| Règle de répartition | `rule-http-80` : TCP 80 vers 8000, SNAT sortant désactivé (la sortie passe par la NAT) |

![Règle, pool et sonde du Load Balancer](captures/12-load-balancer.png)

![Intégrité du backend du Load Balancer](captures/12b-load-balancer-sante.png)

*Figure 12 – Load Balancer : règle `rule-http-80` (TCP 80 vers 8000), pool `bepool-app`, sonde `probe-health`, et état d'intégrité « 100 % des instances sont saines ».*

![Cap90 en ligne derrière le Load Balancer](captures/09-app-azure.png)

*Figure 9 – Cap90 en ligne sur l'URL publique du Load Balancer. Le navigateur signale « Non sécurisé » : l'entrée est en HTTP clair, limite assumée en section 9.*

![Réponse de la sonde de santé /health](captures/10-health.png)

*Figure 10 – réponse de la sonde de santé `GET /health`.*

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

### 6.1 Organisation des dépôts

Deux dépôts publics, dans le compte GitHub du propriétaire : l'application et l'infrastructure.

```
PROJET-Cloud_Computing_Group17/            # dépôt application
├── app/                  # code Flask (routes, services, templates, statiques)
├── function/             # code de l'Azure Function (minuteur nocturne)
├── scripts/              # scripts ponctuels (chargement des médias, migration…)
├── tests/                # tests pytest de l'application
├── Dockerfile            # image Cap90 (utilisateur non root, port 8000)
├── docker-compose.yml    # développement local avec l'émulateur Azurite
├── requirements.txt / requirements-dev.txt
└── .github/workflows/    # ci.yml, publish.yml, deploy-function.yml

PROJET_Cloud_Computing_Group17_Infrastructure/   # dépôt infrastructure
├── main.tf backend.tf providers.tf variables.tf outputs.tf
├── security.tf policy.tf # câblage des modules security et monitoring, policy de tags
├── modules/
│   ├── network/          # VNet, sous-réseaux, NSG, Load Balancer, NAT
│   ├── storage/          # compte, conteneurs, tables, cycle de vie, private endpoint
│   ├── compute/          # VM Spot, cloud-init, Function Flex
│   ├── security/         # identité, ACR, Key Vault, secret
│   └── monitoring/       # Log Analytics, Application Insights, alertes, budget, dashboard
├── envs/prod.tfvars      # valeurs de l'environnement, aucune valeur secrète
├── docs/                 # ce rapport, schémas, captures, documents d'initialisation
└── .github/workflows/    # ci.yml (terraform + gitleaks)
```

Le contrat d'interface (README du dépôt infrastructure) fixe les noms partagés entre les deux dépôts et les membres.

### 6.2 Stratégie de branches

Développement en *trunk-based* : `main` est la seule branche longue, les branches de travail sont courtes (`feat/<sujet>`, `fix/<sujet>`, `docs/<sujet>`, `ci/<sujet>`) et se terminent par une Pull Request. Un modèle de PR commun (description, type de changement, vérifications) est utilisé sur les deux dépôts.

Règles de protection de `main`, identiques sur les deux dépôts :

| Règle | Valeur |
|---|---|
| Pull Request obligatoire | oui, pas de push direct |
| Approbation | 1, du code owner (`CODEOWNERS`) ; invalidée par un nouveau commit |
| Checks obligatoires | application : `lint-test`, `docker-build`, `gitleaks` ; infrastructure : `terraform`, `gitleaks` |
| Branche à jour avec `main` | exigée avant merge |
| Force push et suppression de `main` | interdits |
| Mode de merge | *Squash and merge* uniquement (merge et rebase désactivés), branche supprimée après merge : un commit par PR sur `main` |

Le propriétaire des dépôts garde la possibilité de contourner ces règles pour ses propres PR, qu'il ne peut pas approuver lui-même. Les dépôts sont publics, car la protection de branche n'est pas disponible en dépôt privé sur un compte gratuit.

Les retours de relecture sont écrits dans la review de la PR, avec des remarques **bloquantes** (à traiter avant merge) et **non bloquantes** (à prendre en compte ensuite). Exemple : la relecture du module de stockage a demandé une règle du NSG de `snet-data` pour la Function ; Godwin l'a ajoutée dans la PR suivante.

![Fichier CODEOWNERS](captures/08-codeowners.png)

*Figure 8 – fichier `CODEOWNERS` : le propriétaire du dépôt doit approuver chaque Pull Request.*

![Règles de protection de main : PR, approbation, code owner, branche à jour](captures/03a-protection-main.png)

![Règles de protection de main : checks obligatoires](captures/03b-protection-checks.png)

![Règles de protection de main : force push et suppression interdits](captures/03c-protection-force-push.png)

*Figure 3 – règles de protection de `main` (dépôt application) : Pull Request obligatoire, 1 approbation, review des code owners, approbations invalidées par un nouveau commit, checks `lint-test`, `docker-build` et `gitleaks` obligatoires, branche à jour, force push et suppression interdits.*

![PR bloquée en attente d'approbation](captures/04-pr-bloquee.png)

*Figure 4 – PR bloquée : les checks sont verts mais « Approval required », une approbation est encore nécessaire avant le merge.*

![Réglages de merge : squash seul et suppression automatique des branches](captures/05-reglages-merge.png)

*Figure 5 – réglages de merge : seul « Allow squash merging » est activé, et les branches sont supprimées automatiquement après merge.*

### 6.3 Conventions de commit

Les messages suivent les *Conventional Commits* : `feat:`, `fix:`, `docs:`, `ci:`, `chore:`, avec une portée facultative. Comme le merge est en squash, le titre de la PR devient le message du commit sur `main`. Exemples réels :

- `feat(network): service endpoint Microsoft.KeyVault sur snet-app (#16)`
- `fix(compute): ignore AzureWebJobsStorage ajouté par le provider, max 10 instances (#38)`
- `ci: ajoute le déploiement de la Function par OIDC (#9)`
- `docs: documente le sujet OIDC immuable, l'éviction Spot et l'identité de la Function (#26)`

Aucun secret n'est écrit dans un commit : un job `gitleaks` analyse tout l'historique à chaque PR.

### 6.4 Pipeline CI – application

Workflow `ci.yml`, déclenché sur chaque PR vers `main` et sur chaque push sur `main`.

| Job | Étape | Outil | Objectif |
|---|---|---|---|
| `lint-test` | Récupération du code | `actions/checkout` | Récupérer le code |
| `lint-test` | Lint et format | `ruff check`, `ruff format --check` | Qualité du code |
| `lint-test` | Tests | `pytest` (application et Function, plus de 230 tests) | Vérifier le fonctionnement ; un test absent fait échouer la CI |
| `docker-build` | Build | `docker build` | Vérifier que l'image se construit |
| `docker-build` | Contrôle de l'image | `docker run` | Vérifier l'utilisateur non root, puis démarrer le conteneur et `GET /health` = 200 |
| `gitleaks` | Recherche de secrets | gitleaks | Détecter un secret dans tout l'historique |

Les dépendances de développement sont à versions fixées (`requirements-dev.txt`) et mises en cache pour des résultats reproductibles. L'image publiée n'est pas poussée par ce workflow : la publication est séparée (section 6.6).

![Exécution réussie de la CI de l'application](captures/01-ci-app-verte.png)

*Figure 1 – exécution réussie de la CI de l'application (`lint-test`, `docker-build`, `gitleaks`).*

### 6.5 Pipeline CI – infrastructure

Workflow `ci.yml` du dépôt infrastructure.

| Étape | Commande | Objectif |
|---|---|---|
| Format | `terraform fmt -check -recursive` | Style homogène |
| Init | `terraform init -backend=false` | Préparer la validation sans toucher à l'état distant |
| Validation | `terraform validate` | Syntaxe et cohérence |
| Analyse | `tflint` | Bonnes pratiques (variables inutilisées, versions) |
| Secrets | `gitleaks` | Détecter un secret dans les fichiers et l'historique |

Il n'y a pas de `terraform plan` dans la CI : l'état distant et les pare-feux du Key Vault et du stockage sont filtrés par IP, et donner à la CI un rôle assez large pour planifier et appliquer a été jugé disproportionné pour ce projet. Le `plan` est lancé à la main par un membre de l'équipe, toujours avec `-var-file=envs/prod.tfvars`, et son résultat est collé dans la PR avant l'`apply`.

![Exécution réussie de la CI de l'infrastructure](captures/02-ci-infra-verte.png)

*Figure 2 – exécution réussie de la CI de l'infrastructure (`terraform`, `gitleaks`).*

### 6.6 Pipeline CD

Deux workflows déploient automatiquement après une CI verte sur `main` (ou à la demande), tous deux authentifiés par **OIDC** (`azure/login`), sans mot de passe : un identifiant fédéré de l'identité managée `id-cap90-github` limite l'accès au dépôt applicatif et à la branche `main`.

- **Publication de l'image (`publish.yml`)** : construit l'image Docker et la pousse dans l'ACR sous le tag du SHA du commit (jamais `latest`). Le workflow s'ignore tant que la variable `ACR_NAME` n'est pas définie. Le rôle `AcrPush` de l'identité est attribué par Terraform.
- **Déploiement de la Function (`deploy-function.yml`)** : déploie le dossier `function/` avec `Azure/functions-action` (Flex Consumption, construction à distance). Il supprime d'abord le paramètre `AzureWebJobsStorage` ajouté par le provider Terraform s'il est présent. Rôle `Website Contributor` sur la Function, attribué par Terraform.

La mise à jour de la VM n'est pas automatique : on change `app_image_tag` (SHA publié) dans `envs/prod.tfvars` et un `terraform apply` recrée la VM avec la nouvelle image. Chaque version déployée est donc tracée dans Git.

Deux pièges d'OIDC ont été rencontrés : le refus de créer une application Entra ID (solution : identité managée avec identifiant fédéré) et le sujet OIDC « immuable » envoyé par GitHub (solution : second identifiant fédéré). Le détail est dans [`oidc-github-azure.md`](oidc-github-azure.md) et en section 9.

![Publication de l'image réussie](captures/06-publish-vert.png)

*Figure 6 – publication réussie de l'image dans l'ACR (workflow lancé à la main, tag = SHA du commit).*

![Identifiants fédérés de id-cap90-github dans le portail Azure](captures/07-identifiant-federe.png)

*Figure 7 – identifiants fédérés de l'identité managée `id-cap90-github` : `github-main` (sujet classique) et `github-main-immuable` (sujet immuable envoyé par GitHub).*

![Image cap90 dans l'ACR](captures/20-acr.png)

*Figure 20 – dépôt `cap90` de l'ACR `acrcap90prodfrc` : un tag par SHA de commit, jamais `latest`.*

**Exécutions de référence.** En complément des captures d'écran, voici des exécutions réussies, consultables sur GitHub (les dépôts sont publics) :

| Pipeline | Dépôt | Commit | Date | Lien |
|---|---|---|---|---|
| CI Application (`lint-test`, `docker-build`, `gitleaks`) | application | `64291e0` | 02/12/2026 | [run 46950684373](https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17/actions/runs/46950684373) |
| Publication de l'image dans l'ACR | application | `3bd82bf` | 28/11/2026 | [run 46191653171](https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17/actions/runs/46191653171) |
| Déploiement de la Function | application | `64291e0` | 02/12/2026 | [run 46950999555](https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17/actions/runs/46950999555) |
| CI Infrastructure (`terraform`, `gitleaks`) | infrastructure | `74fe5f1` | 06/12/2026 | [run 47634925495](https://github.com/FOGUERAYAN/PROJET_Cloud_Computing_Group17_Infrastructure/actions/runs/47634925495) |

### 6.7 Organisation de l'Infrastructure as Code

**Modules**

| Module | Ressources créées | Entrées principales | Sorties principales |
|---|---|---|---|
| `network` | VNet, 3 sous-réseaux, NSG app et data, IP publique, Load Balancer, NAT | `name_suffix`, plages des sous-réseaux, `app_port` | `subnet_app_id`, `subnet_data_id`, `subnet_func_id`, `lb_backend_pool_id`, `app_fqdn` |
| `storage` | Compte ZRS, 3 conteneurs, 4 tables, cycle de vie, private endpoint blob, rôles RBAC | `allowed_subnet_ids`, `allowed_ips`, `principal_ids`, `function_principal_ids` | `storage_account_name`, `storage_account_id`, `primary_blob_endpoint` |
| `compute` | VM Spot, NIC, cloud-init, plan et app Flex Consumption, identité de la Function, stockage d'exécution | sous-réseaux, identité et ACR de l'application, `app_image`, Key Vault, stockage | `vm_name`, `function_app_name`, `function_principal_id` |
| `security` | Identité de l'application, ACR, Key Vault, secret, rôles RBAC | `subnet_app_id`, `deployer_ips`, `acr_push_principal_ids` | `app_identity_id`, `app_identity_client_id`, `app_identity_principal_id`, `acr_name`, `acr_login_server`, `key_vault_name`, `key_vault_uri` |
| `monitoring` | Log Analytics, Application Insights, Action Group, test de disponibilité, 3 alertes, budget, dashboard | `alert_email`, `health_url` | `app_insights_connection_string` (sensible), `log_analytics_workspace_id` |

**Variables et configuration.** Les valeurs non secrètes sont dans `envs/prod.tfvars` (`owner`, `location`, `app_image_tag`). Les valeurs sensibles ou propres à la personne qui applique passent par des variables d'environnement, jamais par Git : `ARM_SUBSCRIPTION_ID`, `TF_VAR_alert_email`, `TF_VAR_deployer_ips` (IP sans `/32`) et `TF_VAR_acr_push_principal_ids`. Les secrets d'exécution (clé de session) sont générés par Terraform (`random_password`) et stockés dans le Key Vault.

**Remote state et verrouillage.** L'état est dans le compte de stockage `sttfstatecap90gd`, conteneur `tfstate`, clé `prod.terraform.tfstate` (`backend.tf`). Le verrouillage est automatique : Terraform pose un bail (*lease*) sur le blob pendant un `apply`. Le compte est créé à la main une seule fois (voir ci-dessous).

**Initialisation manuelle (bootstrap).** Actions faites dans le portail ou en Azure CLI, hors Terraform, détaillées dans l'annexe F :
- groupe `rg-cap90-tfstate`, compte de stockage `sttfstatecap90gd` et conteneur `tfstate` (Godwin, [`bootstrap-remote-state.md`](bootstrap-remote-state.md)) ;
- groupe `rg-cap90-ci`, identité managée `id-cap90-github` et ses identifiants fédérés GitHub (Rayan, [`oidc-github-azure.md`](oidc-github-azure.md)) ;
- enregistrement du fournisseur `Microsoft.App` sur l'abonnement.

**Sorties racine**

| Output | Description |
|---|---|
| `app_url` | URL publique de l'application (Load Balancer) |
| `resource_group_name`, `vnet_name` | Groupe de ressources et VNet |
| `vm_name`, `function_app_name` | VM de l'application et Function |
| `storage_account_name`, `storage_account_id`, `primary_blob_endpoint` | Compte de stockage de l'application |
| `subnet_app_id`, `subnet_data_id`, `subnet_func_id` | Sous-réseaux |

### 6.8 Application des principes 12-Factor App

| Facteur | Application dans le projet |
|---|---|
| I. Codebase | Un dépôt pour l'application (code web, Function, scripts), un pour l'infrastructure, versionnés sur GitHub |
| II. Dependencies | `requirements.txt` à versions exactes, image `python:3.12.16-slim-trixie` figée, aucune dépendance système implicite |
| III. Config | Variables d'environnement (`STORAGE_MODE`, `AZURE_STORAGE_ACCOUNT_NAME`, `AZURE_CLIENT_ID`, `SECRET_KEY`) ; le secret est dans le Key Vault, lu au démarrage de la VM, jamais dans le code |
| IV. Backing services | Stockage Blob et Table vus comme des ressources attachées, désignées par le nom du compte ; mode `azurite` en local, `azure` en production, même code |
| V. Build, release, run | Build : la CI construit l'image ; release : image taguée par SHA dans l'ACR et `app_image_tag` dans Git ; run : `docker run` par cloud-init |
| VI. Processes | Application sans état : les données sont dans le stockage, la session est signée avec `SECRET_KEY` |
| VII. Port binding | Gunicorn écoute sur `0.0.0.0:8000` ; le Load Balancer relaie le port 80 vers ce port |
| VIII. Concurrency | 2 workers Gunicorn par conteneur ; montée en charge horizontale prévue par un VMSS derrière le même Load Balancer (non en place, section 4.4) ; la Function passe de 0 à 10 instances |
| IX. Disposability | Démarrage rapide, `--restart always` et arrêt propre de Gunicorn ; après une éviction de la VM Spot, le conteneur repart tout seul avec la VM |
| X. Dev/prod parity | `docker compose` avec Azurite en local, même image et même code ; écart assumé : pas de Key Vault ni d'identité managée en local (clé fournie par `.env`), et pas d'environnement de développement sur Azure |
| XI. Logs | Journaux sur la sortie standard (`--access-logfile -`, sortie non bufferisée) ; la Function envoie ses traces à Application Insights ; l'envoi direct de télémétrie par le code de l'application reste à confirmer |
| XII. Admin processes | Scripts ponctuels dans `scripts/` (chargement des médias, migration des profils, vérification des liens) lancés hors de la VM ; opérations d'administration de la VM par `az vm run-command`, sans SSH |

## 7. Sécurité, gouvernance et supervision

*(Maroua)*

### 7.1 Modèle d'identité

L'application n'utilise aucun identifiant d'authentification statique. Ses composants s'authentifient auprès d'Azure à l'aide d'identités managées, et leurs autorisations sont gérées au moyen du contrôle d'accès basé sur les rôles (RBAC).

**Identité de l'application (user-assigned).** Une identité managée de type user-assigned (`id-cap90-prod-frc-app`) est créée dans le module `security`. La machine virtuelle l'utilise pour récupérer l'image depuis l'Azure Container Registry (ACR), récupérer le secret depuis le Key Vault et accéder au stockage. La variable d'environnement `AZURE_CLIENT_ID` permet à `DefaultAzureCredential` de sélectionner cette identité.

**Pourquoi user-assigned plutôt que system-assigned.**

| Critère | System-assigned | User-assigned |
|---|---|---|
| Cycle de vie | Liée à la VM : supprimée et recréée avec elle | Indépendante de la VM |
| Rôles RBAC | À réattribuer après recréation | Attribués à l'avance et conservés |
| Recréation de la VM | Nécessite de nouvelles attributions de rôles | Les attributions existantes sont conservées |
| Partage entre ressources | Non adaptée au partage entre plusieurs ressources | Peut être associée à plusieurs ressources |

La VM utilise une offre Spot et peut être évincée ou recréée lors des opérations de destruction et de redéploiement. Avec une identité de type system-assigned, les rôles RBAC devraient être réattribués à chaque recréation de la VM. Le choix d'une identité de type user-assigned permet de conserver les attributions de rôles existantes et de simplifier le redéploiement de la VM.

**Identité séparée pour la Function.** La Function utilise sa propre identité managée (`id-cap90-prod-frc-func`), distincte de celle de l'application. Cette séparation respecte le principe du moindre privilège : chaque composant dispose uniquement des autorisations nécessaires à son fonctionnement. L'identité de la Function ne possède notamment pas le rôle Storage Blob Delegator, contrairement à l'identité de l'application, qui utilise ce rôle pour les opérations de délégation d'accès au stockage.

**Identité de la CI.** GitHub Actions s'authentifie auprès d'Azure par fédération d'identité OIDC à l'aide de l'identité managée `id-cap90-github`. Aucun mot de passe ni secret client n'est stocké dans GitHub. Les valeurs conservées dans les variables de configuration (identifiants de l'abonnement, du tenant et du client, ainsi que le nom de l'ACR) sont des identifiants nécessaires à la connexion, mais ne constituent pas des secrets d'authentification.

**Identités des Azure Policies.** Chaque assignation de stratégie Azure utilisant l'effet Modify dispose d'une identité managée de type system-assigned. Chaque identité reçoit le rôle RBAC Contributor au niveau du groupe de ressources afin de pouvoir appliquer les modifications de tags sur les ressources concernées.


### 7.2 Attributions RBAC

Les autorisations sont attribuées selon le principe du moindre privilège. Chaque identité dispose uniquement des permissions nécessaires à son fonctionnement. La portée de chaque attribution RBAC est limitée à la ressource concernée ou, lorsque cela est nécessaire, au groupe de ressources.

| Identité | Rôle | Portée | Justification |
|---|---|---|---|
| Identité de l'application | AcrPull | ACR `acrcap90prodfrc` | Récupérer l'image Docker sans droit de publication |
| Identité de l'application | Key Vault Secrets User | Key Vault `kv-cap90-prod-frc` | Lire les secrets sans pouvoir les modifier |
| Identité de l'application | Storage Blob Data Contributor | Compte `stcap90prodfrc` | Lire et écrire les fichiers |
| Identité de l'application | Storage Table Data Contributor | Compte `stcap90prodfrc` | Lire et écrire les données dans les tables |
| Identité de l'application | Storage Blob Delegator | Compte `stcap90prodfrc` | Générer des liens de partage temporaires (User Delegation SAS) |
| Identité de la Function | Storage Table Data Contributor, Storage Blob Data Contributor | Compte `stcap90prodfrc` | Accéder aux données nécessaires au traitement, sans droit de délégation |
| Identité de la Function | Storage Blob Data Owner | Compte de stockage d'exécution de la Function | Assurer le fonctionnement du plan Flex Consumption |
| Identité de la CI (`id-cap90-github`) | AcrPush | ACR `acrcap90prodfrc` | Publier les images Docker |
| Personne qui lance `terraform apply` | Key Vault Secrets Officer | Key Vault | Créer et gérer le secret applicatif lors du déploiement |
| Identités des policies | Contributor | Groupe de ressources | Autoriser la modification des tags par les stratégies Azure |
| Identité de la CI (`id-cap90-github`) | Website Contributor | Azure Function | Permettre le déploiement de la Function par GitHub Actions |

**Vérification des attributions RBAC.** Les attributions RBAC des identités applicatives ne sont pas définies au niveau de l'abonnement. Leurs portées sont limitées aux ressources concernées ou, lorsque cela est nécessaire, au groupe de ressources. Cette organisation réduit les privilèges accordés et limite les risques d'accès non autorisé.

Les rôles relatifs au stockage sont attribués par le module Terraform `storage`, qui reçoit les identifiants des identités (`principal_id`) en entrée. Cette organisation centralise les attributions RBAC liées au stockage et évite les doublons entre les modules `security` et `storage`.

Après le déploiement, les attributions RBAC de l'identité managée de l'application (`id-cap90-prod-frc-app`) ont été vérifiées dans le portail Azure, dans la rubrique « Attributions de rôles Azure ». Les cinq rôles attendus sont présents sur les ressources correspondantes : AcrPull, Key Vault Secrets User, Storage Blob Data Contributor, Storage Table Data Contributor et Storage Blob Delegator.

![Attributions de rôles de l'identité de l'application](captures/21-roles.png)

*Figure 21 (7.2) – attributions RBAC de l'identité `id-cap90-prod-frc-app` dans le portail Azure : AcrPull, Key Vault Secrets User, Storage Blob Delegator, Storage Table Data Contributor et Storage Blob Data Contributor.*

### 7.3 Gestion des secrets

**Secret applicatif.** La clé `SECRET_KEY`, nécessaire au démarrage de l'application, est générée par Terraform à l'aide de la ressource `random_password` (50 caractères), puis stockée dans Azure Key Vault sous le nom `secret-key`. Elle n'apparaît dans aucun fichier du dépôt GitHub ni dans aucun fichier `.tfvars`. Au démarrage, la VM récupère cette clé depuis Key Vault à l'aide de son identité managée, puis la transmet au conteneur sous forme de variable d'environnement. L'application ne lit pas directement Key Vault : la variable `KEY_VAULT_URL` est prévue dans le contrat d'interface, mais elle n'est pas encore utilisée par le code de l'application.

**Configuration du Key Vault.**

- Modèle d'autorisation RBAC, sans access policies.
- Pare-feu en `Deny` par défaut. Sont autorisés : le sous-réseau `snet-app` (service endpoint `Microsoft.KeyVault`), les IP des déployeurs, et les services Azure de confiance (`bypass = AzureServices`).
- Suppression logique de 7 jours.
- Journaux d'audit (`AuditEvent`) envoyés vers Log Analytics.

![Key Vault kv-cap90-prod-frc : vue d'ensemble](captures/19-keyvault.png)

![Key Vault : pare-feu et réseaux virtuels](captures/19b-keyvault-reseau.png)

*Figure 19 – Key Vault `kv-cap90-prod-frc` : suppression logique activée, protection contre la purge désactivée, tags `environment`, `owner` et `project` ; accès limité aux réseaux et IP sélectionnés (`vnet-cap90-prod-frc`, une adresse de déployeur, masquée).*

**Valeurs fournies hors Git.** L'adresse e-mail utilisée pour les alertes et les adresses IP des déployeurs sont transmises à Terraform au moyen de variables d'environnement lors de l'exécution de la commande `terraform apply`. Ces informations ne sont enregistrées ni dans le dépôt GitHub public, ni dans les fichiers `.tfvars`, ni dans le code source.

**Contrôles.** Une analyse avec Gitleaks est exécutée automatiquement à chaque Pull Request afin de détecter d'éventuels secrets (clés API, mots de passe ou jetons d'authentification) dans les fichiers du dépôt. La vérification doit réussir pour que la Pull Request puisse être fusionnée.

**Options écartées.**

| Option | Raison du rejet |
|---|---|
| Secret en variable d'environnement dans le code ou le `.tfvars` | Secret visible dans Git |
| Secret dans GitHub Secrets, injecté au déploiement | Le secret ne vit pas dans Azure et ne bénéficie ni de l'audit ni du RBAC |
| Access policies du Key Vault | Modèle ancien, moins fin que le RBAC et séparé du reste des rôles Azure |
| Private endpoint pour le Key Vault | Plus robuste, mais coûte environ 7 $ par mois et demande une zone DNS privée. Le service endpoint est gratuit et suffisant ici |

**Limites assumées.** La valeur de `SECRET_KEY` est également enregistrée dans le fichier d'état Terraform (*Terraform State*). Celui-ci est stocké dans un compte de stockage privé et bénéficie du chiffrement au repos. La protection contre la purge (*Purge Protection*) du Key Vault est désactivée afin de faciliter les opérations de destruction et de redéploiement de l'infrastructure.

### 7.4 Tags obligatoires

Trois tags sont utilisés pour identifier les ressources et faciliter leur suivi :

| Tag | Valeur | Description |
|---|---|---|
| `owner` | `team-cap90` | Identifier l'équipe responsable de la ressource |
| `project` | `cap90` | Identifier le projet et faciliter le suivi des coûts associés |
| `environment` | `prod` | Identifier l'environnement de déploiement |

Les trois tags sont définis de manière centralisée dans le fichier racine Terraform (`local.tags`), à partir des variables `owner`, `project` et `environment`. Ils sont ensuite transmis à chaque module à l'aide du paramètre `tags`. Les ressources gérées par Terraform reçoivent ainsi une nomenclature cohérente, sans duplication de la définition des tags. Une stratégie Azure Policy complète ce dispositif pour les ressources créées hors Terraform.


### 7.5 Stratégies Azure Policy

Trois assignations de la stratégie intégrée *Inherit a tag from the resource group if missing* sont configurées afin de garantir la présence des trois tags obligatoires.

| Stratégie | Portée | Objectif |
|---|---|---|
| Inherit a tag from the resource group if missing — `owner` | `rg-cap90-prod-frc` | Ajouter le tag `owner` manquant à partir du groupe de ressources |
| Inherit a tag from the resource group if missing — `project` | `rg-cap90-prod-frc` | Ajouter le tag `project` manquant à partir du groupe de ressources |
| Inherit a tag from the resource group if missing — `environment` | `rg-cap90-prod-frc` | Ajouter le tag `environment` manquant à partir du groupe de ressources |

Une tâche de remédiation (*remediation task*) est créée pour chaque assignation afin de corriger les ressources déjà existantes qui ne possèdent pas les tags attendus. Chaque assignation dispose d'une identité managée de type system-assigned, à laquelle le rôle RBAC Contributor est attribué au niveau du groupe de ressources. Ce rôle fournit les autorisations nécessaires à l'application de la stratégie Azure Policy.

**Comparaison des effets possibles.**

| Effet | Comportement | Avantage | Inconvénient |
|---|---|---|---|
| Deny | Refuse la création d'une ressource non conforme. | Garantit le respect des règles dès le déploiement. | Peut bloquer certains déploiements, notamment si une ressource comme le disque système de la VM ne reçoit pas les tags attendus. |
| Audit | Signale les ressources non conformes sans bloquer leur création. | Permet de surveiller la conformité sans perturber les déploiements. | Ne corrige pas automatiquement les ressources non conformes. |
| Modify | Ajoute les tags manquants à partir de ceux du groupe de ressources. | Corrige automatiquement les tags manquants sans bloquer les déploiements. | N'écrase pas les tags existants et dépend de la présence des tags sur le groupe de ressources. |

L'effet Modify a été retenu afin de corriger automatiquement les tags manquants sans bloquer les déploiements. L'effet Deny a été écarté car certaines ressources Azure, comme le disque système de la VM, peuvent être créées sans tags lors de leur provisionnement. L'effet Audit n'a pas été retenu car il se limite à signaler les ressources non conformes sans les corriger automatiquement.

**Application et vérification.** La PR #30, qui introduit les trois assignations de stratégie, leurs identités managées et les tâches de remédiation, a été fusionnée puis appliquée avec Terraform. L'exécution de `terraform apply` a créé neuf ressources, sans modification ni suppression de ressources existantes.

**Vérification de la conformité (5 décembre 2026).** Dans le portail Azure (Azure Policy → Compliance), chacune des trois assignations évalue 31 ressources du groupe `rg-cap90-prod-frc` : 30 sont conformes (97 %) et une ne l'est pas. La seule ressource non conforme est le groupe d'actions système « Application Insights Smart Detection », créé automatiquement par Azure ; la VM, son disque système, l'ACR, le Key Vault, les alertes, le test de disponibilité et les identités sont conformes.

![Conformité des trois assignations de policy sur les tags](captures/22-policy.png)

![Ressources évaluées par l'assignation du tag owner](captures/22b-policy-ressources.png)

*Figure 22 (7.5) – conformité des trois assignations « Hériter du tag … du groupe de ressources » (97 %, 30 ressources conformes sur 31) et détail des ressources évaluées pour le tag `owner` : la VM et son disque système sont conformes.*

### 7.6 Supervision

Le module `monitoring` déploie les éléments suivants :

- **Log Analytics** (`log-cap90-prod-frc`) : offre Pay-as-you-go, durée de rétention de 30 jours et quota journalier de 0,5 Go afin de maîtriser les coûts.
- **Application Insights** (`appi-cap90-prod-frc`) : configuration de type *workspace-based*. Les données sont stockées dans le workspace Log Analytics et peuvent être interrogées à l'aide du langage KQL.
- **Paramètres de diagnostic de Key Vault** : les événements d'audit sont envoyés vers Log Analytics.
- **Test de disponibilité** (`wt-cap90-prod-frc-health`) : une requête HTTP GET sur le point de terminaison `/health` est exécutée toutes les cinq minutes depuis trois régions.
- **Action Group** (`ag-cap90-prod-frc`) : permet l'envoi de notifications par e-mail en cas de déclenchement d'une alerte.

La variable `APPLICATIONINSIGHTS_CONNECTION_STRING` est prévue dans le contrat d'interface de l'application. Toutefois, son utilisation effective par le code n'étant pas confirmée, la télémétrie applicative ne peut pas être considérée comme entièrement validée. La réception des données de télémétrie dans Application Insights doit être vérifiée dans le portail Azure, notamment via Live Metrics ou Logs.

**Correctif apporté.** Azure ajoute automatiquement un tag système de type `hidden-link` au test de disponibilité. Cette modification entraînait un écart permanent dans le résultat de `terraform plan`, même en l'absence de changement volontaire de configuration. Pour éviter cette différence récurrente, un bloc `lifecycle { ignore_changes = [tags] }` a été ajouté afin que Terraform ignore les modifications des tags effectuées automatiquement par Azure (PR #29).

![Application Insights : requêtes, temps de réponse et disponibilité sur 30 jours](captures/23-appinsights.png)

*Figure 23 – Application Insights `appi-cap90-prod-frc` sur 30 jours : le test de disponibilité de `/health` est actif (la courbe de disponibilité chute pendant les arrêts de la VM, avec une moyenne de 26 %) ; seules 2 requêtes serveur sont enregistrées, ce qui rejoint la limite sur la télémétrie envoyée par le code de l'application.*

### 7.7 Règles d'alerte

Plusieurs règles d'alerte sont configurées pour suivre la disponibilité, les erreurs HTTP, la latence et la consommation du budget.

| Alerte | Signal | Condition | Sévérité | Fenêtre | Fréquence |
|---|---|---|---|---|---|
| Disponibilité | `availabilityResults/availabilityPercentage` (moyenne) | Inférieure à 90 % | 1 – Error | 15 min | 5 min |
| Erreurs HTTP | `requests/failed` (nombre) | Supérieur à 5 | 2 – Warning | 5 min | 1 min |
| Latence | `requests/duration` (moyenne) | Supérieure à 2 000 ms | 3 – Informational | 15 min | 5 min |
| Budget | Budget mensuel du groupe de ressources | 80 % consommé (réel) et 100 % (prévisionnel) sur 50 € | — | Mensuelle | Mensuelle |

L'alerte « Erreurs HTTP » s'appuie sur la métrique `requests/failed`, qui comptabilise les requêtes en échec, notamment les réponses HTTP dont le code est supérieur ou égal à 400. Cette métrique ne permet donc pas d'isoler uniquement les erreurs serveur 5xx. Une détection plus précise nécessiterait une requête KQL filtrant les codes de réponse HTTP concernés.

![Règles d'alerte Azure Monitor](captures/24-alertes.png)

*Figure 24 (7.7) – les trois règles d'alerte de métrique sur Application Insights, activées. Les niveaux de sévérité sont ceux du portail (1 – Error, 2 – Warning, 3 – Informational).*

### 7.8 Tableau de bord

Le tableau de bord `dash-cap90-prod-frc` est déployé à l'aide de Terraform. Il regroupe une description du service, le nombre total de requêtes et le nombre de requêtes en échec. Ces indicateurs permettent de suivre rapidement l'activité de l'application et d'identifier d'éventuels problèmes de réponse.

![Tableau de bord Cap90 - Supervision](captures/25-dashboard.png)

*Figure 25 (7.8) – tableau de bord « Cap90 - Supervision » : description, requêtes et requêtes en échec (aucune requête sur les dernières 24 heures, la VM étant arrêtée).*

### 7.9 Limites de cette section

Les choix techniques présentés comportent plusieurs limites :

- **Gestion des secrets** : la valeur de `SECRET_KEY` est présente dans le fichier d'état Terraform (*Terraform State*). Celui-ci doit donc rester privé et bénéficier d'une protection renforcée.
- **Protection du Key Vault** : la protection contre la purge (*Purge Protection*) est désactivée afin de faciliter les opérations de destruction et de redéploiement de l'infrastructure.
- **Azure Container Registry** : l'ACR utilise le niveau Basic, qui ne permet pas de configurer un accès réseau privé.
- **Surveillance des erreurs HTTP** : l'alerte utilise la métrique `requests/failed`, qui comptabilise les réponses HTTP en échec sans distinguer uniquement les erreurs serveur 5xx.
- **Accès au Key Vault** : sa protection réseau repose sur un Service Endpoint et non sur un Private Endpoint.
- **Gestion des droits de l'équipe** : les autorisations RBAC et les droits liés aux stratégies Azure (Azure Policy) accordés aux membres de l'équipe peuvent être plus étendus que ceux des identités applicatives.
- **Télémétrie applicative** : l'envoi direct de données de télémétrie par le code de l'application vers Application Insights reste à confirmer.
- **Clés d'accès du compte de stockage** : les clés d'accès du compte de stockage restent activées (`shared_access_key_enabled = true`), ce qui constitue une limite par rapport à une authentification reposant exclusivement sur les identités managées.
- **Droits du déployeur** : le rôle Key Vault Secrets Officer dépend de l'identité qui exécute `terraform apply`. Un changement de déployeur peut entraîner le remplacement de cette attribution RBAC.

## 8. Analyse des coûts

*(Maroua)*

Les estimations de coûts sont exprimées en dollars américains (USD) pour la région Azure France Central. Elles constituent des ordres de grandeur et ne représentent pas une facture réelle. Les montants dépendent notamment de la durée de fonctionnement des ressources, du volume de données stockées, du trafic réseau et du niveau d'utilisation des services. Les tarifs peuvent également varier selon les conditions tarifaires Azure.

| Ressource | SKU / niveau | Usage | Coût mensuel estimé (USD) |
|---|---|---|---|
| Machine virtuelle | Standard_F1als_v7, Spot | 1 VM, 730 h | 8 à 11 $ |
| Disque de la VM | Standard SSD | 1 disque | 2 à 3 $ |
| Load Balancer | Standard | 1 | Environ 18 $ |
| IP publiques | Standard, statiques | 2 IP | Environ 7 $ |
| NAT Gateway | Standard | 1 | Environ 33 $ |
| Private Endpoint Blob | Standard | 1 | Environ 7 $ |
| Azure Function | Flex Consumption | 1 exécution par nuit | À vérifier |
| Stockage d'exécution de la Function | Azure Storage | Faible utilisation | Moins de 0,10 $ |
| Container Registry | Basic | 1 registre | Environ 5 $ |
| **Sous-total des ressources chiffrées** | | | **Environ 80,10 à 84,10 $** |

**Analyse des coûts estimés.** Les estimations disponibles permettent d'identifier les principaux postes de dépenses de l'infrastructure. Les quatre ressources suivantes — Load Balancer, IP publiques, NAT Gateway et Private Endpoint Blob — représentent environ 65 USD par mois. En ajoutant le Container Registry (environ 5 USD), le sous-total atteint environ 70 USD par mois, hors machine virtuelle, disque, stockage, Function, supervision, tests de disponibilité et alertes.

En intégrant la machine virtuelle et son disque, estimés respectivement entre 8 et 11 USD et entre 2 et 3 USD par mois, ainsi que le stockage d'exécution de la Function (moins de 0,10 USD), le sous-total des ressources chiffrées atteint environ 80,10 à 84,10 USD par mois. Ce calcul considère le coût de la Function comme nul ou négligeable ; celui-ci reste à confirmer selon l'utilisation et les éventuelles franchises gratuites. Ce montant demeure une estimation partielle et ne représente pas le coût total de l'infrastructure, car plusieurs services ne sont pas encore chiffrés.

**Observation des coûts en conditions réelles.** La mesure réalisée par l'équipe en conditions réelles fait apparaître un coût d'environ 2,5 USD par jour lorsque le Load Balancer, la NAT Gateway et la machine virtuelle sont déployés simultanément. Cette valeur correspond à une observation ponctuelle et dépend notamment de la durée réelle de fonctionnement des ressources. Elle ne doit donc pas être confondue avec une estimation mensuelle calculée sur la base d'une infrastructure active 24 h/24.

**Relevé réel dans Cost Management (6 décembre 2026).** Pour le groupe `rg-cap90-prod-frc`, le coût cumulé en décembre est de **11,59 €**, la prévision du mois de **61,33 €** pour un budget de **50 €** par mois (budget créé le 1er novembre 2026). Par service, la NAT Gateway représente 5,15 €, Azure Monitor 2,46 €, le réseau virtuel 2,27 €, le Container Registry 0,78 € et le stockage environ 0,4 €. La NAT Gateway est donc bien le premier poste, ce qui confirme l'estimation ci-dessus ; la prévision dépasse légèrement le budget si l'infrastructure reste déployée tout le mois.

![Budget du groupe de ressources](captures/26-budget.png)

![Analyse des coûts du groupe de ressources](captures/26b-cost-analysis.png)

*Figure 26 – budget mensuel de 50 € et analyse des coûts réels du groupe de ressources (portail Azure, Cost Management).*

### 8.1 Hypothèses

- Une seule machine virtuelle (VM), considérée comme fonctionnant en continu sur une période de 730 heures pour l'estimation mensuelle.
- Un trafic faible, correspondant à un projet de démonstration utilisé par quelques utilisateurs.
- Un volume limité de données stockées, estimé à quelques gigaoctets.
- Une utilisation limitée des services de supervision et de la Function, dont les coûts dépendent du volume de logs ingérés et du nombre d'exécutions.

En pratique, l'infrastructure n'est pas déployée en permanence. L'équipe exécute la commande `terraform destroy` lorsqu'elle ne travaille pas sur le projet, ce qui réduit fortement la facture réelle par rapport à une estimation mensuelle basée sur un fonctionnement continu. Cette économie dépend toutefois des ressources conservées et des éventuels coûts qui continuent à être facturés après la destruction.

### 8.2 Pistes d'optimisation

**NAT Gateway.** La NAT Gateway représente l'un des principaux postes de coût. Elle permet à la VM d'accéder à Internet, notamment pour installer Docker et télécharger l'image du conteneur. Pour un environnement de démonstration, il serait possible de la supprimer lorsque l'accès Internet sortant n'est plus nécessaire, ou de la remplacer par une IP publique associée à la VM. Cette dernière solution pourrait réduire certains coûts, mais augmenterait la surface d'exposition réseau et nécessiterait des règles de sécurité adaptées.

**VM Spot.** L'utilisation d'une VM Spot permet de réduire le coût de calcul par rapport à une VM classique. En contrepartie, Azure peut interrompre cette VM en fonction de la disponibilité des capacités. Ce compromis est acceptable pour un projet de démonstration, mais moins adapté à une application de production nécessitant une disponibilité continue.

**Destruction de l'infrastructure hors période de travail.** L'exécution de `terraform destroy` lorsque l'infrastructure n'est pas utilisée constitue le principal levier de réduction des coûts dans le cadre de cet abonnement étudiant. Le redéploiement est ensuite réalisé avec Terraform. Les données nécessaires doivent toutefois être sauvegardées avant la destruction afin d'éviter toute perte.

**Supervision.** La fréquence du test de disponibilité et le nombre de régions utilisées peuvent être réduits pour limiter les coûts. Le quota journalier d'ingestion de Log Analytics, fixé à 0,5 Go, ainsi que la rétention des données de 30 jours permettent également de maîtriser les dépenses liées à la supervision.

**Budget et alertes de coût.** Un budget mensuel de 50 € est configuré pour le groupe de ressources. Des alertes sont prévues à 80 % de consommation réelle et à 100 % de consommation prévisionnelle afin de prévenir l'équipe et d'anticiper les éventuels dépassements. Ces alertes permettent de suivre les dépenses, mais ne bloquent pas automatiquement la consommation.

**Tags.** Les tags `project` et `owner` permettent d'identifier les ressources associées au projet et à l'équipe dans Azure Cost Management. Ils facilitent l'analyse et le suivi des coûts, sans réduire directement les dépenses.

## 9. Limites et enseignements tirés

*(Rayan, avec les retours de chacun)*

### 9.1 Ce qui n'a pas été réalisé

- **Mise à l'échelle automatique de l'application** : une seule VM, pas de VMSS (voir section 4.4).
- **HTTPS** : l'entrée publique est en HTTP sur le port 80, sans certificat ni redirection.
- **Private endpoint pour les tables, le Key Vault et l'ACR** : seul le blob a un private endpoint (les tables passent par le service endpoint, le Key Vault par un service endpoint, l'ACR Basic n'a pas de réseau privé).
- **`terraform plan` et `apply` dans la CI** : ils sont lancés à la main (section 6.5).
- **Rappels par e-mail** : la Function journalise les rappels ; le canal e-mail est prévu pour une version suivante.
- **Télémétrie applicative** : l'application ne lit pas encore la chaîne de connexion Application Insights ni `KEY_VAULT_URL` ; la réception de requêtes dans Application Insights reste à confirmer.
- **Alerte précise sur les erreurs 5xx** : l'alerte utilise `requests/failed`, qui compte aussi les codes 4xx ; une requête KQL serait plus fine.
- **Protection CSRF et cookie de session `Secure`** : non traités dans l'application ; le risque est limité (pas de mot de passe).
- **Alternatives non testées** : App Service, Container Apps et AKS n'ont été étudiés que sur le papier (section 4.5).

### 9.2 Faiblesses connues

- **Disponibilité** : une seule VM en Spot, qui peut être évincée (arrivé les 28/11 et 02/12) ; l'application est alors indisponible jusqu'à `az vm start`. La VM est aussi arrêtée volontairement entre les séances de travail pour limiter le coût : l'application n'est en ligne que pendant les tests et les démonstrations.
- **HTTP clair** : pas de chiffrement du trafic entre l'utilisateur et le Load Balancer.
- **État Terraform** : la valeur de `SECRET_KEY` y est enregistrée ; il doit rester privé (compte de stockage privé et chiffré). La chaîne de connexion Application Insights y est aussi.
- **Key Vault** : la protection contre la purge est désactivée pour permettre un `destroy` puis un redéploiement.
- **Clés d'accès du stockage** : l'accès par clé reste activé côté compte (nécessaire à certaines lectures du provider), alors que l'application et la Function utilisent leur identité ; le stockage d'exécution de la Function n'a pas de règles réseau.
- **Règles de sortie** : seules les règles entrantes sont restreintes par les NSG ; le trafic sortant reste ouvert.
- **Un seul environnement et une seule région** : pas d'environnement de développement sur Azure.
- **`apply` depuis un poste** : il dépend de l'IP de la personne qui applique (pare-feux du Key Vault et du stockage) et de ses droits sur l'abonnement.
- **Rôles élevés** : les droits des membres sur l'abonnement (Owner, Contributor, administrateur RBAC) sont plus larges que ceux des identités applicatives.

### 9.3 Difficultés rencontrées

| Difficulté | Cause | Solution apportée |
|---|---|---|
| Création d'une application Entra ID refusée (`Insufficient privileges`) | Sur Azure for Students, le compte est propriétaire de l'abonnement mais n'a aucun droit sur l'annuaire du tenant de l'école | Identité managée user-assigned `id-cap90-github` avec identifiant fédéré GitHub : ressource Azure ordinaire, toujours sans mot de passe |
| Protection de branche indisponible | Non disponible en dépôt privé sur un compte GitHub gratuit | Dépôts rendus publics, après vérification qu'aucun secret n'était présent (fichiers et historique) |
| Dépendances d'ordre entre membres | Le nom de l'ACR bloquait la publication de l'image et la VM ; le réseau devait précéder le stockage | Contrat d'interface écrit dès le début et mis à jour à chaque décision ; ordre de merge planifié |
| Écarts de noms entre l'application et l'infrastructure | Noms de variables d'environnement différents de ceux prévus (`STORAGE_ACCOUNT_NAME`, `STORAGE_MODE`, `SECRET_KEY`) | Contrat aligné sur le code de l'application |
| Création de la VM impossible | Quota de 0 vCPU sur la famille `Falsv7`, demande d'augmentation refusée, autres tailles sans quota ou bloquées | VM Spot de même taille, sur le quota *low-priority* |
| Éviction de la VM Spot | Azure peut éteindre une VM Spot faute de capacité | `eviction_policy = Deallocate` (VM éteinte, pas supprimée), relance par `az vm start`, alerte de disponibilité par e-mail |
| Échec de la connexion OIDC (`AADSTS700213`) | GitHub envoie un sujet « immuable » avec les identifiants numériques du propriétaire et du dépôt | Second identifiant fédéré avec ce sujet, plus sûr que le nom seul |
| Création de la Function bloquée au bout de 30 minutes | Fournisseur `Microsoft.App` non enregistré sur l'abonnement (`ServiceAssociationLink`) | Enregistrement du fournisseur, documenté comme prérequis |
| Host de la Function qui ne démarre pas (erreur 500) | Le provider Terraform ajoute un `AzureWebJobsStorage` à clé vide qui passe avant les paramètres d'identité | Suppression à la main, `ignore_changes` ciblé dans Terraform, et nettoyage dans le workflow de déploiement |
| Function bloquée vers le stockage | Le NSG de `snet-data` n'autorisait que `snet-app` | Règle `Allow-HTTPS-From-Func` ajoutée à la suite de la relecture |
| `plan` en erreur 403 (`ForbiddenByFirewall`) | Les pare-feux du Key Vault et du stockage n'acceptent que les sous-réseaux et les IP déclarées ; l'IP du déployeur change | Ajout de la nouvelle IP par Azure CLI (plan de gestion) puis relance du `plan` |
| 10 modifications inattendues dans un `plan` | `plan` lancé sans `-var-file` : le tag `owner` changeait partout | `plan` toujours lancé avec `-var-file=envs/prod.tfvars` |
| Policy de tags : `deny` contre `modify` | Le disque système de la VM est créé sans tags par Azure : un `deny` bloquerait chaque recréation | Effet `modify` (héritage des tags du groupe de ressources) avec une identité par assignation et une remédiation |
| Lecture du secret échouant juste après un `apply` | Les rôles RBAC mettent parfois plusieurs minutes à se propager | Réessais toutes les 15 secondes dans le script de démarrage, arrêt en erreur plutôt qu'application avec une clé vide |
| Apply de la policy risquant de modifier les pare-feux | Un `plan` fait depuis un autre poste montrait des changements sur les règles IP et le rôle du déployeur | `apply` fait par la personne dont l'IP figure dans `deployer_ips`, après vérification que le plan ne montre que les 9 ajouts |

### 9.4 Améliorations possibles

Avec plus de temps ou un abonnement complet :

- **Entrée HTTPS** avec Application Gateway et pare-feu applicatif (WAF) ou Front Door, et redirection HTTP vers HTTPS.
- **VMSS avec autoscale** (ou Container Apps) sur un quota non limité, derrière le même Load Balancer, avec le même démarrage.
- **CD complet** : `terraform plan` et `apply` dans la CI avec une identité OIDC aux droits ciblés et une approbation manuelle, plus des environnements de développement et de production.
- **Réseau privé de bout en bout** : private endpoints pour les tables, le Key Vault et l'ACR (niveau Premium), accès par clé du stockage désactivé.
- **Supervision plus fine** : télémétrie envoyée par le code de l'application, alerte KQL sur les erreurs 5xx, tableaux de bord enrichis.
- **Multi-région** et rotation automatique du secret applicatif.
- **Réduction des coûts** : remplacer la NAT Gateway par une règle de sortie du Load Balancer.

### 9.5 Enseignements



- **Rayan :** écrire le contrat d'interface avant le code évite la plupart des écarts entre membres ; vérifier l'état réel d'Azure et pas seulement le code (quota, fournisseurs, sujets OIDC) fait gagner du temps ; protéger `main` et écrire les remarques de relecture dans les reviews rend le travail traçable.
- **Godwin :** le quota à 0 vCPU, qui a imposé la VM Spot, a montré qu'il faut tenter un déploiement réel très tôt plutôt que de se fier au seul `plan`. Les pièges du provider (fournisseur `Microsoft.App`, paramètre `AzureWebJobsStorage`) ont appris à lire le journal d'activité Azure et à documenter chaque contournement.
- **Maroua :** la gouvernance demande de penser aux effets de bord : un `deny` aurait bloqué le disque système de la VM, d'où l'effet `modify`. Un `plan` lancé depuis un autre poste ne dit pas la même chose (pare-feux par IP, rôle du déployeur), et les rôles RBAC se propagent avec un délai, d'où les réessais au démarrage de la VM.
- **Hafsatou :** concevoir le stockage à partir de la fréquence d'accès (Hot, Cool, suppression à 30 jours, ZRS) et de l'accès sans clé (identités managées, User Delegation SAS). Tester d'abord en local avec Azurite puis en réel a permis de séparer les erreurs de code des erreurs d'infrastructure.

## 10. Annexes

*(Rayan)*

### A. Liens

| Élément | Lien |
|---|---|
| Dépôt application | https://github.com/FOGUERAYAN/PROJET-Cloud_Computing_Group17 |
| Dépôt infrastructure | https://github.com/FOGUERAYAN/PROJET_Cloud_Computing_Group17_Infrastructure |
| URL de l'application (VM démarrée) | http://cap90-prod-frc.francecentral.cloudapp.azure.com |
| Schémas draw.io | [`diagrams/`](diagrams/) |
| Contrat d'interface | README du dépôt infrastructure |
| Captures d'écran | [`captures/`](captures/) et [`captures.md`](captures.md) |

### B. Prérequis

- Abonnement Azure (Azure for Students), droit Owner sur l'abonnement pour les attributions de rôles et la policy.
- Azure CLI, Terraform 1.9.8 (version de la CI, `>= 1.6` exigée), Docker, Git, GitHub CLI.
- Compte GitHub propriétaire des deux dépôts ; fournisseur `Microsoft.App` enregistré sur l'abonnement.

### C. Déploiement depuis zéro

1. Cloner les deux dépôts et se connecter : `az login`, puis `export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)`.
2. Enregistrer le fournisseur : `az provider register --namespace Microsoft.App --wait`.
3. Créer le stockage du remote state (`rg-cap90-tfstate`, `sttfstatecap90gd`, conteneur `tfstate`) : voir [`bootstrap-remote-state.md`](bootstrap-remote-state.md).
4. Créer l'identité de CI `id-cap90-github` (groupe `rg-cap90-ci`) avec ses deux identifiants fédérés : voir [`oidc-github-azure.md`](oidc-github-azure.md). Noter son `principalId` et son `clientId`.
5. Dans le dépôt application, définir les secrets `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` et les variables `ACR_NAME` et `FUNCTION_APP_NAME`.
6. Exporter les variables hors Git : `TF_VAR_alert_email`, `TF_VAR_deployer_ips='["<IP sans /32>"]'`, `TF_VAR_acr_push_principal_ids='["<principalId>"]'`.
7. Dans `PROJET_Cloud_Computing_Group17_Infrastructure` : `terraform init`, puis `terraform apply -var-file=envs/prod.tfvars -target=module.security` pour créer d'abord l'ACR, l'identité et le Key Vault.
8. Publier l'image : lancer le workflow `publish` (ou laisser la CI le faire après un merge) et noter le SHA de l'image dans l'ACR.
9. Renseigner ce SHA dans `app_image_tag` de `envs/prod.tfvars`, puis `terraform plan -var-file=envs/prod.tfvars` (vérifier qu'il n'y a ni destruction ni modification inattendue) et `terraform apply -var-file=envs/prod.tfvars`.
10. Déployer le code de la Function : workflow `deploy-function` (après la CI) ; vérifier que `taches_nocturnes` est enregistrée.
11. Vérifier l'application avec la sortie `app_url` (`/health` doit répondre 200).

Le déploiement complet depuis zéro suivant ces étapes n'a pas été rejoué de bout en bout : les étapes ont été faites une par une et vérifiées au fil du projet.

### D. Destruction de l'infrastructure

```
terraform destroy -var-file=envs/prod.tfvars
```

Ensuite, supprimer à la main ce qui est hors Terraform : `az group delete --name rg-cap90-ci` (identité de CI) et, en fin de projet seulement, `az group delete --name rg-cap90-tfstate` (état distant). Le Key Vault est purgé à la destruction par le comportement par défaut du provider ; la protection contre la purge est désactivée.

### E. Liste de vérification avant le rendu

- ☑ Dépôt application et dépôt infrastructure publics (accessibles au professeur), README complets
- ☑ Pipelines avec au moins une exécution réussie (CI, publication, déploiement de la Function)
- ☑ Branches `main` protégées
- ☑ Aucun secret dans le code ni dans l'historique (analyse `gitleaks` à chaque PR)
- ☑ Tags obligatoires présents (policy appliquée), alertes configurées
- ☑ Rapport dans `docs/` (Markdown)
- ☐ Application accessible via son URL publique : la VM est arrêtée entre les séances, à redémarrer pour la démonstration
- ☐ Redéploiement complet testé depuis zéro avec les README : non rejoué de bout en bout

### F. Actions manuelles réalisées sur Azure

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

### G. Usage d'assistants d'intelligence artificielle

**Outils.** Claude Code (Anthropic), utilisé en ligne de commande dans les dépôts de l'équipe. Aucun secret, clé ni identifiant d'abonnement n'a été saisi dans les échanges ; les valeurs sensibles passent par des variables d'environnement ou des secrets GitHub.

**Usage par membre.**

| Membre | Outil | Usage | Validation |
|---|---|---|---|
| Rayan | Claude Code | Analyse des deux dépôts, diagnostic des conflits de la PR #1, protection de `main`, CODEOWNERS, squash seul, workflows CI (ruff, pytest, build Docker, gitleaks, terraform, actionlint), publication de l'image et déploiement de la Function par OIDC, relecture technique des PR des autres membres, contrat d'interface, rapport, captures | Relu par Rayan ; actions Azure et GitHub (secrets, variables, identifiant fédéré, protections, merges) exécutées après accord explicite |
| Godwin | Claude Code (mention « Generated with Claude Code » dans la PR #39) | Travaux concernés : réseau, VM, Function. Détail de l'usage non précisé par l'intéressé à la date du rendu | Relecture de ses PR par le code owner, `terraform plan` collé dans les PR, vérification dans le portail Azure |
| Hafsatou | Aucun outil d'IA identifié dans l'historique des dépôts (PR et commits) | Travaux concernés : application, stockage, Function. Déclaration individuelle non fournie à la date du rendu | Relecture de ses PR par le code owner, tests et lint de la CI |
| Maroua | Aucun outil d'IA identifié dans l'historique des dépôts (PR et commits) | Travaux concernés : sécurité, supervision, policy. Déclaration individuelle non fournie à la date du rendu | Relecture de ses PR par le code owner, `terraform plan` collé dans les PR |

**Garde-fous.** Les PR passent par une review humaine (1 approbation, code owner obligatoire, CI verte requise, squash seul). Les remarques de relecture sont écrites dans les reviews, avec la distinction bloquant / non bloquant. Les changements d'infrastructure passent par un `terraform plan` collé dans la PR avant l'`apply`, fait à la main par un membre de l'équipe.

**Limites constatées.**

- L'assistant a commis des erreurs corrigées en revue : noms de sorties erronés dans le contrat (`snet_*_id` au lieu de `subnet_*_id`), fusion qui avait pris la mauvaise version d'un fichier, remarque de relecture mal attribuée dans une PR, commentaire de PR contenant des caractères d'échappement.
- Il ne voit pas les abonnements des autres membres : l'état réel d'Azure (ACR, Function, quotas) n'a été confirmé que par les membres qui y ont accès.
- Certaines affirmations techniques (sujet OIDC, quota des VM, comportement du provider Flex Consumption) n'ont été confirmées qu'après essai réel : des erreurs d'apply et de connexion ont servi de contrôle.

**Traces dans l'historique.** Huit commits (4 de l'application, 4 de l'infrastructure) portent un trailer `Co-Authored-By: Claude`, créés avant que l'équipe décide de ne plus en mettre. L'historique partagé n'a pas été réécrit. Le message de squash de la PR #39 contient aussi une mention « Generated with Claude Code ».

**Propriété intellectuelle et responsabilité.** Le code et la documentation sont validés et assumés par l'équipe. Les textes générés ont été relus et corrigés avant intégration.
