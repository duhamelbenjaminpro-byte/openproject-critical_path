# openproject-critical_path

[![CI](https://github.com/duhamelbenjaminpro-byte/openproject-critical_path/actions/workflows/ci.yml/badge.svg)](https://github.com/duhamelbenjaminpro-byte/openproject-critical_path/actions/workflows/ci.yml)
[![Licence : GPL v3](https://img.shields.io/badge/Licence-GPLv3-blue.svg)](LICENSE)
[![OpenProject 17](https://img.shields.io/badge/OpenProject-17.x-1a67a3.svg)](https://www.openproject.org)

**Affichez le chemin critique de vos projets dans le diagramme de Gantt d'[OpenProject](https://www.openproject.org).**

Le chemin critique est la chaîne de tâches qui fixe la date de fin d'un projet : si l'une
d'elles prend un jour de retard, tout le projet prend un jour de retard. Ce plugin le calcule
avec la **méthode du chemin critique (CPM)** et l'affiche en rouge, directement dans le Gantt
et dans l'export PDF.

🇬🇧 **[Read in English](README.md)** (version de référence)

> **Pourquoi ce plugin ?** OpenProject ne calcule pas le chemin critique nativement. C'est une
> demande ouverte sur le suivi officiel :
> [#26231 « Communicate the critical path as part of the project timeline »](https://community.openproject.org/work_packages/26231).
> Ce plugin comble ce manque en attendant une version officielle.
> Projet communautaire, sans lien avec OpenProject GmbH ni approuvé par elle.

---

## Sommaire

**Pour tous**
1. [Ce que vous obtenez](#1-ce-que-vous-obtenez)
2. [Avant de commencer](#2-avant-de-commencer)
3. [Quelle installation ai-je ?](#3-quelle-installation-ai-je-)
4. [Installer avec Docker](#4-installer-avec-docker)
5. [Installer sur une installation standard (paquets)](#5-installer-sur-une-installation-standard-paquets)
6. [L'activer dans OpenProject](#6-lactiver-dans-openproject)
7. [Vérifier que ça fonctionne](#7-vérifier-que-ça-fonctionne)
8. [Utilisation](#8-utilisation)
9. [Mises à jour](#9-mises-à-jour)
10. [Désinstallation](#10-désinstallation)
11. [Dépannage](#11-dépannage)
12. [FAQ](#12-faq)

**Pour les développeurs et administrateurs**

13. [Fonctionnement](#13-fonctionnement)
14. [Organisation du dépôt](#14-organisation-du-dépôt)
15. [Environnement de développement](#15-environnement-de-développement)
16. [Tests et intégration continue](#16-tests-et-intégration-continue)
17. [Adapter le plugin](#17-adapter-le-plugin)
18. [Installation depuis les sources](#18-installation-depuis-les-sources)
19. [Optionnel : mises à jour automatiques (Docker)](#19-optionnel--mises-à-jour-automatiques-docker)
20. [Sécurité](#20-sécurité)
21. [Limites](#21-limites)
22. [Contribuer, licence](#22-contribuer-licence)

---

## 1. Ce que vous obtenez

| Fonction | Description |
|---|---|
| **Une case « Afficher le chemin critique »** | Dans la barre d'outils du Gantt. Votre choix est mémorisé par votre navigateur. |
| **Tâches critiques en rouge** | Les tâches et jalons du chemin critique passent en rouge ; les lots parents (phases, lots…) qui les contiennent sont entourés de rouge ; une marque rouge apparaît à gauche de leurs lignes. |
| **Durée du projet** | Affichée à côté de la case, en jours ouvrés. |
| **Export PDF** | Dans *Exporter → PDF → Gantt*, les tâches critiques sont en rouge et leurs parents en rouge clair. |
| **Suit vos données** | Utilise la *Durée* de chaque tâche, les relations *suit / précède* et leur décalage, et la hiérarchie parent/enfant. Recalcul automatique quand vous déplacez une barre. |
| **Sûr** | Lecture seule (ne modifie jamais vos projets), respecte les droits (chacun ne voit que ce qu'il voyait déjà), détecte les dépendances circulaires. |
| **Langues** | Français et anglais. |

## 2. Avant de commencer

Il vous faut :

* **OpenProject 17** (testé sur la 17.9). La version 18 n'a pas encore été testée.
* Un **accès administrateur** au serveur (ligne de commande) et à OpenProject.
* **Du temps et des ressources pour une compilation** : l'installation reconstruit l'interface
  web d'OpenProject. Comptez **15 à 40 minutes**, **au moins 4 Go de RAM libre** (6 Go
  conseillés), environ **15 Go de disque libre** (Docker) et un **accès Internet** (pour
  télécharger les dépendances de compilation). Avec Docker, OpenProject reste en ligne pendant
  la compilation ; avec les paquets, prévoyez une plage de maintenance.
* **Une sauvegarde** d'OpenProject avant toute modification
  ([guide officiel](https://www.openproject.org/docs/installation-and-operations/operation/backing-up/)).
* `git` sur le serveur (pour télécharger le plugin).

## 3. Quelle installation ai-je ?

| Si… | Vous avez… | Suivez |
|---|---|---|
| `docker ps` affiche **un seul** conteneur de l'image `openproject/openproject` | Docker **tout-en-un** | [4.2](#42-conteneur-tout-en-un-docker-run) |
| `docker ps` affiche **plusieurs** conteneurs (`web`, `worker`, `db`, `proxy`…) | Docker **Compose** | [4.3](#43-docker-compose-installation-officielle) |
| La commande `openproject` existe (`which openproject`) et OpenProject a été installé avec `apt`, `dnf`, `yum` ou `zypper` | Installation par **paquets** (DEB/RPM) | [5](#5-installer-sur-une-installation-standard-paquets) |
| OpenProject tourne depuis un dépôt git | Installation **depuis les sources** | [18](#18-installation-depuis-les-sources) |

---

## 4. Installer avec Docker

Les images officielles contiennent une interface déjà compilée. Pour ajouter le plugin, vous
construisez **votre propre image** à partir de l'image officielle, puis vous demandez à Docker
de l'utiliser.

### 4.1 Construire l'image (toutes les installations Docker)

```bash
# 1. Télécharger le plugin
git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git
cd openproject-critical_path

# 2. Construire une image nommée "openproject-cp:17" (15 à 40 minutes)
docker build -f docker/Dockerfile -t openproject-cp:17 .
```

Conseils :
* Pour construire sur une **version précise** d'OpenProject (conseillé : celle que vous utilisez
  aujourd'hui) :
  `docker build -f docker/Dockerfile --build-arg OP_BASE=openproject/openproject:17.9.8 -t openproject-cp:17 .`
* Partez toujours de l'image **complète** (`17`, `17.9.8`…), jamais d'un tag `-slim` : l'image
  slim ne peut pas recompiler l'interface. L'image obtenue fonctionne avec toutes les
  installations ci-dessous, y compris le Compose officiel qui utilise `-slim` par défaut.
* Le build s'arrête en erreur si le plugin est absent du résultat : un build réussi signifie
  que le plugin est bien intégré.

> Pourquoi pas le Dockerfile de la documentation OpenProject ? Il ne fonctionne que pour les
> plugins sans code d'interface. [`docker/Dockerfile`](docker/Dockerfile) contourne deux pièges
> des images officielles (expliqués dans ses commentaires).

### 4.2 Conteneur tout-en-un (`docker run`)

Relancez la nouvelle image **exactement comme avant**, avec les mêmes volumes et réglages ;
seul le nom de l'image change. Vos données sont dans les volumes et sont conservées.

```bash
docker stop openproject
docker rm openproject          # supprime le conteneur seulement, PAS vos volumes de données

docker run -d -p 8080:80 --name openproject \
  -e OPENPROJECT_HOST__NAME=openproject.example.com \
  -e SECRET_KEY_BASE=<votre-secret-key-base-actuelle> \
  -v /var/lib/openproject/pgdata:/var/openproject/pgdata \
  -v /var/lib/openproject/assets:/var/openproject/assets \
  openproject-cp:17
```

⚠️ Réutilisez votre `SECRET_KEY_BASE` **actuelle** et vos chemins (voir comment le conteneur a
été lancé, ou `docker inspect openproject`). Une clé différente rend les sessions et les
données chiffrées illisibles.

Si vous gérez ce conteneur avec votre propre `docker-compose.yml`, remplacez seulement la ligne
de l'image :

```yaml
    image: openproject-cp:17
    pull_policy: never      # l'image n'existe que sur votre machine
```

puis `docker compose up -d`. Exemple complet :
[`docker/docker-compose.example.yml`](docker/docker-compose.example.yml) +
[`docker/.env.example`](docker/.env.example).

### 4.3 Docker Compose (installation officielle)

Pour l'[installation Compose officielle](https://www.openproject.org/docs/installation-and-operations/installation/docker-compose/)
(dépôt `openproject-docker-compose`), **ne modifiez pas** son `docker-compose.yml`. Ajoutez
plutôt un fichier de surcharge :

```bash
# Dans le dossier qui contient le docker-compose.yml officiel
cp /chemin/vers/openproject-critical_path/docker/docker-compose.override.example.yml docker-compose.override.yml
docker compose up -d
```

Ce fichier ([`docker/docker-compose.override.example.yml`](docker/docker-compose.override.example.yml))
fait utiliser `openproject-cp:17` aux services `web`, `worker`, `cron` et `seeder` ; la base de
données, le cache et le proxy ne changent pas.

Passez ensuite à [6. L'activer dans OpenProject](#6-lactiver-dans-openproject).

---

## 5. Installer sur une installation standard (paquets)

Cette procédure suit le guide officiel
« [Adding plugins (DEB/RPM packages)](https://www.openproject.org/docs/installation-and-operations/configuration/plugins/) ».
Toutes les commandes se lancent en administrateur (`sudo`).

**Étape 1 – Télécharger le plugin**

```bash
sudo git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git /opt/openproject-critical_path
sudo chmod -R a+rX /opt/openproject-critical_path      # OpenProject doit pouvoir le lire
```

**Étape 2 – Le déclarer à OpenProject**

```bash
sudo tee /etc/openproject/Gemfile.custom > /dev/null <<'EOF'
group :opf_plugins do
  gem "openproject-critical_path", path: "/opt/openproject-critical_path"
end
EOF

sudo openproject config:set CUSTOM_PLUGIN_GEMFILE="/etc/openproject/Gemfile.custom"
```

Si `/etc/openproject/Gemfile.custom` existe déjà (autres plugins), **ajoutez** la ligne `gem`
dans son bloc `group :opf_plugins do … end` au lieu d'écraser le fichier.

**Étape 3 – Demander la reconstruction de l'interface**

Le plugin contient du code d'interface, ce réglage est donc **obligatoire** :

```bash
sudo openproject config:set RECOMPILE_ANGULAR_ASSETS="true"
```

**Étape 4 – Appliquer (15 à 40 minutes)**

```bash
sudo openproject configure
```

`configure` réapplique votre configuration, installe le plugin, reconstruit l'interface et
redémarre OpenProject. En cas d'échec, vérifiez la RAM libre (4 Go minimum) et les inodes
disque, comme l'indique le guide officiel.

Passez ensuite à [6. L'activer dans OpenProject](#6-lactiver-dans-openproject).

---

## 6. L'activer dans OpenProject

Le plugin ajoute un **module** de projet et une **permission**, comme toute fonction d'OpenProject.

**Option A – à la main (interface web)**

1. *Administration → Plugins* : `openproject-critical_path` apparaît.
2. Pour chaque projet : *Paramètres du projet → Modules* → cochez **Chemin critique** → *Enregistrer*.
3. *Administration → Utilisateurs et permissions → Rôles et permissions* : pour chaque rôle
   concerné, cochez **Voir le chemin critique** (le rôle doit aussi avoir *Voir les lots de
   travaux*) → *Enregistrer*.

**Option B – partout d'un coup (script)**

[`contrib/enable-everywhere.sh`](contrib/enable-everywhere.sh) active le module sur **tous les
projets**, l'active **par défaut sur les nouveaux projets** et donne la permission à **tous les
rôles qui voient déjà les lots de travaux**. Il ne la donne jamais aux rôles intégrés
*Non-membre* et *Anonyme*. Vous pouvez le relancer à tout moment (par exemple après avoir créé
un rôle).

```bash
cd openproject-critical_path
sudo contrib/enable-everywhere.sh docker openproject   # Docker : nom du conteneur
                                                        # (Compose officiel : nom du conteneur "web" affiché par docker ps)
sudo contrib/enable-everywhere.sh package              # installation par paquets
```

## 7. Vérifier que ça fonctionne

1. Ouvrez un projet dont les tâches ont des **durées** et des **relations suit / précède**.
2. Ouvrez son **diagramme de Gantt**. Une case **Afficher le chemin critique** est dans la barre
   d'outils. Sinon, faites une fois **Ctrl+F5** (le navigateur peut garder l'ancienne interface
   en cache).
3. Cochez-la. À côté apparaît `(durée : N j ouvrés)` et des barres passent en rouge.
4. *⋮ → Exporter → PDF → Gantt* : les mêmes tâches sont en rouge dans le PDF.

## 8. Utilisation

* **Barre rouge** = tâche critique : tout retard sur elle retarde la fin du projet.
  **Contour rouge** = phase/lot parent contenant une tâche critique.
  **Couleur normale** = la tâche a une *marge* et peut glisser sans retarder le projet.
* Le résultat vaut ce que vaut votre planning. Le calcul utilise :
  * le champ **Durée** de chaque tâche (jours ouvrés). Sans durée mais avec une date de début et
    de fin, l'écart entre les dates est utilisé ; sans rien, la tâche est ignorée (jamais rouge) ;
  * les relations **suit / précède**, avec leur **décalage** (jours entre les deux tâches) ;
  * la **hiérarchie** : une relation posée sur un parent s'applique à tous ses enfants.
* Les tâches indépendantes (sans relation) sont comparées à la plus longue chaîne : la plus
  longue est critique.
* Après avoir **déplacé** une barre, le chemin critique se met à jour environ 1,5 s plus tard.
* La durée affichée est la longueur du chemin critique en **jours ouvrés**, pas en jours calendaires.
* La case est un réglage d'affichage personnel. Le **PDF** est coloré dès que le module est
  activé dans le projet.

## 9. Mises à jour

### Mettre à jour le plugin

```bash
cd /chemin/vers/openproject-critical_path && git pull
```
* **Docker** : reconstruisez l'image (4.1) et redémarrez (`docker compose up -d`, ou 4.2 pour `docker run`).
* **Paquets** : `sudo openproject configure`.

### Mettre à jour OpenProject

* **Docker** : ne vous contentez **pas** de télécharger l'image officielle : vos conteneurs
  utilisent `openproject-cp`. Reconstruisez l'image sur la nouvelle version, puis redémarrez :
  ```bash
  docker build -f docker/Dockerfile --pull --build-arg OP_BASE=openproject/openproject:17 -t openproject-cp:17 .
  docker compose up -d        # ou recréez le conteneur tout-en-un (4.2)
  ```
  Avec le Compose officiel, mettez à jour les autres images en nommant leurs services, par
  exemple `docker compose pull db cache proxy` (noms de votre `docker-compose.yml`).
  Pour automatiser tout cela, voir [19](#19-optionnel--mises-à-jour-automatiques-docker).
* **Paquets** : la procédure habituelle (`apt-get install --only-upgrade openproject` ou
  équivalent, puis `sudo openproject configure`) reconstruit le plugin automatiquement, car le
  Gemfile personnalisé et le réglage de recompilation sont conservés.

> ⚠️ Avant de passer à une **nouvelle version majeure** (ex. 17 → 18), vérifiez qu'une version
> compatible du plugin existe dans ce dépôt.

## 10. Désinstallation

Le plugin ne stocke rien dans ses propres tables : le retirer est propre.

* **Docker** : revenez à l'image officielle (`openproject/openproject:17` dans `docker run`, ou
  supprimez `docker-compose.override.yml` / remettez la ligne `image:`), puis `docker compose up -d`.
* **Paquets** : retirez la ligne `gem "openproject-critical_path" …` de
  `/etc/openproject/Gemfile.custom`, puis `sudo openproject configure`. Si aucun autre plugin
  n'en a besoin, vous pouvez ensuite remettre `RECOMPILE_ANGULAR_ASSETS` à `false`.

Le module *Chemin critique* peut rester indiqué comme activé dans certains projets : c'est sans effet.

## 11. Dépannage

| Symptôme | Que faire |
|---|---|
| Le plugin est listé mais **pas de case** | Ctrl+F5. Vérifiez que le module est activé dans le projet. Toujours rien : ouvrez un ticket avec votre version d'OpenProject et une capture (voir [CONTRIBUTING](CONTRIBUTING.md)). |
| La case affiche **« accès refusé »** | Module non activé dans ce projet, ou votre rôle n'a pas *Voir le chemin critique*. |
| **« Dépendance circulaire détectée »** | Des tâches se suivent en boucle (A → B → … → A). Corrigez les relations. |
| **« Trop de calculs demandés »** | Plus de 20 calculs par minute pour votre compte. Attendez une minute. |
| **Aucune barre rouge** alors que la case fonctionne | Vérifiez durées et relations. Si les marques des lignes sont rouges mais pas les barres, votre version dessine les barres autrement : voir [17](#17-adapter-le-plugin). |
| **Le build Docker se termine en ~30 secondes** | L'interface n'a pas été recompilée. Utilisez le `docker/Dockerfile` de ce dépôt. |
| Erreur de build **`undefined class/module ActiveRecord::ConnectionAdapters::PostgreSQL::`** | Idem : utilisez le `docker/Dockerfile` de ce dépôt (il gère ce cas). |
| Build ou `configure` interrompu / mémoire insuffisante | Libérez de la RAM : la compilation de l'interface demande 4 à 6 Go. |
| **PDF non coloré** | Module désactivé dans ce projet ou utilisateur sans permission. Les journaux contiennent `[critical_path]`. |

## 12. FAQ

**Est-ce que ça modifie mes projets ?** Non. Le plugin lit seulement les tâches et les relations.

**Un utilisateur peut-il voir des tâches qu'il ne voit pas d'habitude ?** Non. Le calcul de chaque
utilisateur n'utilise que les lots de travaux qu'il a le droit de voir.

**Pourquoi mon résultat diffère de MS Project / Primavera ?** Ce plugin utilise uniquement les
dépendances et les durées (fin → début, le seul type géré par OpenProject). Les contraintes de
dates, les échéances et le nivellement des ressources ne sont pas pris en compte.

**Est-ce que ça ralentit OpenProject ?** Le calcul est rapide (linéaire) et son résultat est mis
en cache 5 minutes, rafraîchi dès qu'une tâche ou une relation change. Des plafonds protègent
les gros projets (5 000 lots, 20 000 relations).

**Compatible OpenProject Enterprise / Cloud ?** Il fonctionne sur les installations auto-hébergées
(Community ou Enterprise sur site). OpenProject Cloud n'accepte pas de plugins personnalisés.

---

## 13. Fonctionnement

```
Navigateur (application Angular d'OpenProject)
  PluginModule ─► CriticalPathUi
     • surveille la page (MutationObserver sur <html> + événements Turbo)
     • insère la case dans la barre d'outils du Gantt visible
     • GET /projects/:id/critical_path  (cookie de session, même origine)
     • ajoute des classes CSS aux lignes et barres critiques
                    │ JSON
Rails (dans OpenProject)
  CriticalPathController#show
     • authorize (module activé + :view_critical_path), limite 20/min/utilisateur
  CriticalPath::CalculationService
     • WorkPackage.visible(user) + relations "follows", plafonds, Rails.cache
  CriticalPath::Cpm            ◄── Ruby pur, sans dépendance Rails, testé unitairement
     • tri topologique (Kahn) → passe avant → passe arrière → marge totale
  PDF : GanttBuilderPatch (ajouté au GanttBuilder d'OpenProject) colore les barres
```

**Algorithme.** Les lots feuilles sont les nœuds (durée = champ *Durée*). Les relations posées
sur des parents sont reportées sur leurs feuilles. Passe avant `ES = max(EF(préd) + décalage)`,
`EF = ES + d` ; passe arrière `LF = min(LS(succ) − décalage)`, `LS = LF − d` ; marge totale
`LS − ES` ; critique si marge = 0. Un parent est marqué si l'une de ses feuilles est critique.
Les tâches non planifiées ne sont jamais critiques ; un cycle renvoie une erreur.

**API.** `GET /projects/:project_id/critical_path` →

```json
{
  "project_duration": 42,
  "critical_ids": [12, 15, 18],
  "critical_parent_ids": [10],
  "unscheduled_ids": [],
  "tasks": { "12": { "es": 0, "ef": 5, "ls": 0, "lf": 5, "total_float": 0 } },
  "computed_at": "2026-11-27T10:00:00+01:00"
}
```
`403` = module désactivé ou permission manquante · `422 {"error"}` = cycle ou plafonds ·
`429 {"error"}` = limite de débit. Les temps sont des décalages en jours ouvrés, pas des dates.

Détails complets (en anglais) : [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## 14. Organisation du dépôt

| Chemin | Contenu |
|---|---|
| `lib/openproject-critical_path.rb`, `lib/open_project/critical_path*.rb` | Point d'entrée du gem, moteur Rails (enregistrement, module, permission, branchement PDF). |
| `lib/open_project/critical_path/patches/gantt_builder_patch.rb` | Coloration de l'export PDF Gantt. |
| `app/controllers/critical_path_controller.rb` | Point d'accès JSON, autorisation, limite de débit. |
| `app/services/critical_path/cpm.rb` | **L'algorithme CPM** (Ruby pur). |
| `app/services/critical_path/calculation_service.rb` | Chargement des données, plafonds, cache. |
| `app/services/critical_path/export_highlighter.rb` | Identifiants critiques pour le PDF (respecte les droits). |
| `config/routes.rb`, `config/locales/` | Route ; traductions serveur (`*.yml`) et interface (`js-*.yml`). |
| `frontend/module/main.ts`, `frontend/module/critical-path-ui.ts` | Point d'entrée Angular ; case, appel API, coloration. |
| `test/cpm_test.rb` | Tests unitaires de l'algorithme. |
| `docker/` | Dockerfile, surcharge Compose et exemples. |
| `contrib/` | Scripts d'administration : activation partout, mises à jour Docker automatiques. |
| `docs/ARCHITECTURE.md` | Notes de conception, points de couplage, pistes d'évolution. |

## 15. Environnement de développement

1. Installez un environnement de développement OpenProject en suivant le
   [guide officiel](https://www.openproject.org/docs/development/development-environment/)
   (branche 17.x, par ex. `release/17.9`).
2. Clonez ce dépôt à côté et déclarez-le dans le `Gemfile.plugins` d'OpenProject :
   ```ruby
   group :opf_plugins do
     gem "openproject-critical_path", path: "../openproject-critical_path"
   end
   ```
3. Dans le dossier d'OpenProject :
   ```bash
   bundle install
   bundle exec rake openproject:plugins:register_frontend   # relie frontend/module à l'application Angular
   bin/dev                                                   # serveurs de développement Rails + frontend
   ```
4. Les modifications Ruby sont rechargées automatiquement ; le frontend est recompilé par le
   serveur de développement. Relancez `register_frontend` si vous ajoutez des fichiers frontend.

## 16. Tests et intégration continue

```bash
ruby test/cpm_test.rb      # tests de l'algorithme, sans OpenProject (Ruby >= 3.2)
npx -y -p typescript@5.4.5 tsc --noEmit --strict --target es2020 --lib es2020,dom \
    frontend/module/critical-path-ui.ts                       # vérification de types du frontend
shellcheck contrib/*.sh contrib/auto-update/*.sh             # scripts d'administration
```

GitHub Actions ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) lance les mêmes
vérifications à chaque push et pull request (actions épinglées par empreinte, jeton en lecture seule).

## 17. Adapter le plugin

| Pour changer… | Modifiez |
|---|---|
| Les sélecteurs CSS du Gantt (après une mise à jour d'OpenProject) | `SELECTORS` dans `frontend/module/critical-path-ui.ts` |
| Les couleurs à l'écran | `ensureStyles()` dans `frontend/module/critical-path-ui.ts` |
| Les couleurs du PDF | `CRITICAL_COLOR`, `CRITICAL_PARENT_COLOR` dans `gantt_builder_patch.rb` |
| Les plafonds, la durée du cache | `MAX_*`, `CACHE_TTL` dans `calculation_service.rb` |
| La limite de débit | `rate_limit` dans `critical_path_controller.rb` |
| L'algorithme (tâches quasi critiques, échéances…) | `cpm.rb` + un test dans `test/cpm_test.rb` |
| Les textes / une nouvelle langue | `config/locales/<langue>.yml` et `config/locales/js-<langue>.yml` |

**Quand une nouvelle version d'OpenProject casse l'affichage :** ouvrez un Gantt, F12,
inspectez la barre d'outils et une barre, comparez avec `SELECTORS` et le CSS de
`ensureStyles()`, ajustez, reconstruisez. La partie serveur et le branchement PDF écrivent un
avertissement au lieu d'échouer si leurs points d'accroche changent.

`CriticalPath::Cpm` ne dépend pas de Rails : vous pouvez le copier dans n'importe quel projet Ruby.

## 18. Installation depuis les sources

Dans une copie des sources d'OpenProject (production) :

```bash
cat >> Gemfile.plugins <<'EOF'
group :opf_plugins do
  gem "openproject-critical_path", path: "/opt/openproject-critical_path"
end
EOF
bundle install
npm ci
RAILS_ENV=production bundle exec rake openproject:plugins:register_frontend assets:precompile
# puis redémarrez OpenProject (processus web et worker)
```

## 19. Optionnel : mises à jour automatiques (Docker)

Pour les installations Docker **tout-en-un**, [`contrib/auto-update/`](contrib/auto-update)
fournit un script et un minuteur systemd qui, chaque nuit :

* suit `openproject/openproject:<MAJEURE>` : **versions mineures et correctives uniquement** ;
  une nouvelle version majeure déclenche seulement une alerte ;
* attend qu'une nouvelle image ait 3 jours (quarantaine) ;
* reconstruit l'image si OpenProject **ou le plugin** a changé et vérifie le résultat **avant**
  tout arrêt ;
* fait une sauvegarde à froid, déploie, contrôle `/health_checks/default` et **revient en
  arrière automatiquement** (image et données) en cas d'échec ;
* peut envoyer une **copie chiffrée hors site** de chaque sauvegarde (`age` + `rsync`).

```bash
sudo git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git /opt/openproject-critical_path
cd /opt/openproject-critical_path
sudo install -m 750 contrib/auto-update/op-auto-update.sh /usr/local/sbin/op-auto-update.sh
sudo install -m 600 contrib/auto-update/op-auto-update.conf.example /etc/op-auto-update.conf   # puis modifiez-le
sudo op-auto-update.sh --check     # code de sortie 10 = mise à jour disponible
sudo op-auto-update.sh             # premier passage : à la main, suivez /var/log/op-auto-update.log
sudo install -m 644 contrib/auto-update/op-auto-update.service contrib/auto-update/op-auto-update.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now op-auto-update.timer
```

Votre `docker-compose.yml` doit utiliser `image: openproject-cp:<MAJEURE>` avec
`pull_policy: never`. **Testez d'abord à la main et gardez des sauvegardes indépendantes** : la
mise à jour automatique d'un système en production comporte toujours un risque.

## 20. Sécurité

* **Autorisations** : filtre `authorize` standard d'OpenProject (module activé +
  `view_critical_path`). Seuls `WorkPackage.visible(user)` et les relations entre lots visibles
  sont utilisés : rien n'est révélé que l'utilisateur ne pouvait déjà voir.
* **Injections / XSS** : pas de SQL écrit à la main ; l'interface est construite avec
  `textContent` (jamais `innerHTML`) ; l'identifiant de projet est encodé ; seuls des
  identifiants entiers sont acceptés depuis le serveur.
* **Disponibilité** : plafonds (5 000 lots, 20 000 relations), limite de débit
  (20 requêtes/minute/utilisateur), cache (5 minutes, invalidé à chaque modification).
* **Vie privée** : les journaux ne contiennent que des identifiants, compteurs et durées.
* **Chaîne d'approvisionnement** : aucune dépendance tierce ; le script de mise à jour épingle
  l'image de base par empreinte ; les actions de la CI sont épinglées par empreinte.

Signalez les vulnérabilités en privé : voir [SECURITY.md](SECURITY.md).

## 21. Limites

* Dépendances fin → début uniquement (le seul type géré par OpenProject).
* Les contraintes de dates des tâches planifiées manuellement et les échéances sont ignorées
  (pas de marge négative).
* Calcul projet par projet ; les relations vers d'autres projets sont ignorées.
* L'interface dépend de la structure des pages d'OpenProject et peut demander une adaptation
  après une mise à jour majeure.
* Testé sur OpenProject 17.9 (Docker tout-en-un). Les retours sur d'autres installations sont bienvenus.

## 22. Contribuer, licence

Les contributions sont bienvenues, en français ou en anglais : voir
[CONTRIBUTING.md](CONTRIBUTING.md) et le [journal des versions](CHANGELOG.md).

Sous licence [GNU General Public License v3.0](LICENSE), comme OpenProject.
OpenProject est une marque déposée d'OpenProject GmbH ; ce projet en est indépendant.
