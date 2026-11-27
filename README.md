# openproject-critical_path

[![CI](https://github.com/duhamelbenjaminpro-byte/openproject-critical_path/actions/workflows/ci.yml/badge.svg)](https://github.com/duhamelbenjaminpro-byte/openproject-critical_path/actions/workflows/ci.yml)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![OpenProject 17](https://img.shields.io/badge/OpenProject-17.x-1a67a3.svg)](https://www.openproject.org)

**See the critical path of your projects in the [OpenProject](https://www.openproject.org) Gantt chart.**

The critical path is the chain of tasks that sets the end date of a project: if one of
them slips by a day, the whole project slips by a day. This plugin computes it with the
classic **Critical Path Method (CPM)** and shows it in red, directly in the Gantt chart and
in the PDF export.

🇫🇷 **[Lire en français](README.fr.md)**

> **Why this plugin?** OpenProject does not compute the critical path natively. It is an open
> request on the official tracker:
> [#26231 "Communicate the critical path as part of the project timeline"](https://community.openproject.org/work_packages/26231).
> This plugin fills the gap until it exists upstream.
> It is a community project, not affiliated with or endorsed by OpenProject GmbH.

---

## Contents

**For everyone**
1. [What you get](#1-what-you-get)
2. [Before you start](#2-before-you-start)
3. [Which installation do I have?](#3-which-installation-do-i-have)
4. [Install with Docker](#4-install-with-docker)
5. [Install on a standard (package) installation](#5-install-on-a-standard-package-installation)
6. [Turn it on in OpenProject](#6-turn-it-on-in-openproject)
7. [Check that it works](#7-check-that-it-works)
8. [How to use it](#8-how-to-use-it)
9. [Updating](#9-updating)
10. [Uninstalling](#10-uninstalling)
11. [Troubleshooting](#11-troubleshooting)
12. [FAQ](#12-faq)

**For developers and administrators**

13. [How it works](#13-how-it-works)
14. [Repository layout](#14-repository-layout)
15. [Development setup](#15-development-setup)
16. [Tests and CI](#16-tests-and-ci)
17. [Adapting the plugin](#17-adapting-the-plugin)
18. [Install from source](#18-install-from-source)
19. [Optional: unattended updates (Docker)](#19-optional-unattended-updates-docker)
20. [Security](#20-security)
21. [Limitations](#21-limitations)
22. [Contributing, license](#22-contributing-license)

---

## 1. What you get

| Feature | Description |
|---|---|
| **A "Show critical path" checkbox** | In the Gantt toolbar. Your choice is remembered by your browser. |
| **Critical tasks in red** | Tasks and milestones on the critical path turn red; the parent work packages (phases, lots…) that contain them get a red outline; a red mark appears at the left of their rows. |
| **Project duration** | Displayed next to the checkbox, in working days. |
| **PDF export** | In *Export → PDF → Gantt*, critical tasks are red and their parents light red. |
| **Follows your data** | Uses the *Duration* of each task, the *follows / precedes* relations and their lag, and the parent/child hierarchy. Recomputed automatically when you move a bar. |
| **Safe** | Read-only (it never modifies your projects), respects permissions (each user only sees what they could already see), detects circular dependencies. |
| **Languages** | English and French. |

## 2. Before you start

You need:

* **OpenProject 17** (tested on 17.9). Version 18 has not been tested yet.
* **Administrator access** to the server (command line) and to OpenProject.
* **Time and resources for one compilation**: installing the plugin rebuilds OpenProject's
  web interface. This takes **15 to 40 minutes**, needs **at least 4 GB of free RAM**
  (6 GB recommended), about **15 GB of free disk** (Docker) and **Internet access**
  (to download build dependencies). OpenProject keeps running during the compilation on Docker;
  on a package installation, plan a maintenance window.
* **A backup** of OpenProject before any change
  ([official backup guide](https://www.openproject.org/docs/installation-and-operations/operation/backing-up/)).
* `git` on the server (to download the plugin).

## 3. Which installation do I have?

| If… | You have… | Follow |
|---|---|---|
| `docker ps` shows **one** container from the image `openproject/openproject` | Docker **all-in-one** | [4.2](#42-all-in-one-container-docker-run) |
| `docker ps` shows **several** containers (`web`, `worker`, `db`, `proxy`…) | Docker **Compose** | [4.3](#43-docker-compose-official-setup) |
| The command `openproject` exists (`which openproject`) and OpenProject was installed with `apt`, `dnf`, `yum` or `zypper` | **Package** (DEB/RPM) installation | [5](#5-install-on-a-standard-package-installation) |
| You run OpenProject from a git checkout | **Source** installation | [18](#18-install-from-source) |

---

## 4. Install with Docker

The official OpenProject images contain an already-compiled interface. To add the plugin, you
build **your own image** on top of the official one, then tell Docker to use it.

### 4.1 Build the image (all Docker setups)

```bash
# 1. Download the plugin
git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git
cd openproject-critical_path

# 2. Build an image named "openproject-cp:17" (15-40 minutes)
docker build -f docker/Dockerfile -t openproject-cp:17 .
```

Tips:
* To build on a **precise OpenProject version** (recommended, use the version you run today):
  `docker build -f docker/Dockerfile --build-arg OP_BASE=openproject/openproject:17.9.8 -t openproject-cp:17 .`
* Always build from the **full** image (`17`, `17.9.8`…), never from a `-slim` tag: the slim
  image cannot recompile the interface. The resulting image works for every setup below,
  including the Compose setup that uses `-slim` by default.
* The build stops with an error if the plugin is missing from the result, so a successful build
  means the plugin is in.

> Why not the Dockerfile from the OpenProject documentation? It only works for plugins without
> interface code. [`docker/Dockerfile`](docker/Dockerfile) handles two traps of the official
> images (explained in its comments).

### 4.2 All-in-one container (`docker run`)

Start the new image **exactly like before**, with the same volumes and settings; only the image
name changes. Your data is in the volumes and is kept.

```bash
docker stop openproject
docker rm openproject          # removes the container only, NOT your data volumes

docker run -d -p 8080:80 --name openproject \
  -e OPENPROJECT_HOST__NAME=openproject.example.com \
  -e SECRET_KEY_BASE=<your-existing-secret-key-base> \
  -v /var/lib/openproject/pgdata:/var/openproject/pgdata \
  -v /var/lib/openproject/assets:/var/openproject/assets \
  openproject-cp:17
```

⚠️ Reuse your **current** `SECRET_KEY_BASE` and paths (see how you started the container, or
`docker inspect openproject`). A different secret makes sessions and encrypted data unreadable.

If you manage this container with your own `docker-compose.yml`, just replace the image line:

```yaml
    image: openproject-cp:17
    pull_policy: never      # the image only exists on your machine
```

then run `docker compose up -d`. A complete example:
[`docker/docker-compose.example.yml`](docker/docker-compose.example.yml) +
[`docker/.env.example`](docker/.env.example).

### 4.3 Docker Compose (official setup)

For the [official Compose setup](https://www.openproject.org/docs/installation-and-operations/installation/docker-compose/)
(`openproject-docker-compose` repository), you **do not edit** its `docker-compose.yml`. Add an
override file instead:

```bash
# In the directory that contains the official docker-compose.yml
cp /path/to/openproject-critical_path/docker/docker-compose.override.example.yml docker-compose.override.yml
docker compose up -d
```

The override ([`docker/docker-compose.override.example.yml`](docker/docker-compose.override.example.yml))
makes the `web`, `worker`, `cron` and `seeder` services use `openproject-cp:17`; the database,
cache and proxy are untouched.

Then go to [6. Turn it on in OpenProject](#6-turn-it-on-in-openproject).

---

## 5. Install on a standard (package) installation

This follows the official guide
"[Adding plugins (DEB/RPM packages)](https://www.openproject.org/docs/installation-and-operations/configuration/plugins/)".
All commands are run as an administrator (`sudo`).

**Step 1 – Download the plugin**

```bash
sudo git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git /opt/openproject-critical_path
sudo chmod -R a+rX /opt/openproject-critical_path      # OpenProject must be able to read it
```

**Step 2 – Declare it to OpenProject**

```bash
sudo tee /etc/openproject/Gemfile.custom > /dev/null <<'EOF'
group :opf_plugins do
  gem "openproject-critical_path", path: "/opt/openproject-critical_path"
end
EOF

sudo openproject config:set CUSTOM_PLUGIN_GEMFILE="/etc/openproject/Gemfile.custom"
```

If `/etc/openproject/Gemfile.custom` already exists (other plugins), **add** the `gem` line inside
its `group :opf_plugins do … end` block instead of overwriting the file.

**Step 3 – Ask OpenProject to rebuild its interface**

The plugin has interface code, so this setting is **required**:

```bash
sudo openproject config:set RECOMPILE_ANGULAR_ASSETS="true"
```

**Step 4 – Apply (15-40 minutes)**

```bash
sudo openproject configure
```

`configure` re-applies your existing configuration, installs the plugin, rebuilds the
interface and restarts OpenProject. If it fails, check free RAM (4 GB minimum) and disk
inodes, as explained in the official guide.

Then go to [6. Turn it on in OpenProject](#6-turn-it-on-in-openproject).

---

## 6. Turn it on in OpenProject

The plugin adds a project **module** and a **permission**, like any OpenProject feature.

**Option A – by hand (in the web interface)**

1. *Administration → Plugins*: `openproject-critical_path` is listed.
2. For each project: *Project settings → Modules* → tick **Critical path** → *Save*.
3. *Administration → Users and permissions → Roles and permissions*: for each role that should
   use it, tick **View critical path** (the role also needs *View work packages*) → *Save*.

**Option B – everywhere at once (script)**

[`contrib/enable-everywhere.sh`](contrib/enable-everywhere.sh) enables the module on **all
projects**, makes it **on by default for new projects**, and grants the permission to **all
roles that can already view work packages**. It never grants it to the built-in *Non member*
and *Anonymous* roles. You can run it again at any time (for example after creating a role).

```bash
cd openproject-critical_path
sudo contrib/enable-everywhere.sh docker openproject   # Docker: name of the container
                                                        # (official Compose setup: use the "web" container name shown by docker ps)
sudo contrib/enable-everywhere.sh package              # package installation
```

## 7. Check that it works

1. Open a project that has tasks with **durations** and **follows / precedes relations**.
2. Open its **Gantt chart**. A checkbox **Show critical path** is in the toolbar.
   If not, press **Ctrl+F5** once (your browser may keep the old interface in cache).
3. Tick it. Next to it you see `(duration: N working days)` and some bars turn red.
4. *⋮ → Export → PDF → Gantt*: the same tasks are red in the PDF.

## 8. How to use it

* **Red bar** = critical task: any delay on it delays the project end.
  **Red outline** = a phase/parent that contains a critical task.
  **Normal colour** = the task has some *float* (margin) and can slip without delaying the project.
* The result is only as good as your plan. The computation uses:
  * the **Duration** field of each task (working days). A task with no duration but with a start
    and end date uses that span; a task with neither is ignored (never red);
  * **follows / precedes** relations, including their **lag** (days between the two tasks);
  * the **hierarchy**: a relation set on a parent applies to all its children.
* Independent tasks (no relation) are compared to the longest chain: the longest is critical.
* After you **drag** a bar, the critical path refreshes automatically about 1.5 s later.
* The duration shown is the length of the critical path in **working days**, not calendar days.
* The checkbox is a personal display setting. The **PDF** is coloured whenever the module is
  enabled in the project.

## 9. Updating

### Updating the plugin

```bash
cd /path/to/openproject-critical_path && git pull
```
* **Docker**: rebuild the image (4.1) and restart (`docker compose up -d`, or 4.2 for `docker run`).
* **Package**: `sudo openproject configure`.

### Updating OpenProject itself

* **Docker**: do **not** just pull the official image: your containers use `openproject-cp`.
  Rebuild the image on the new version, then restart:
  ```bash
  docker build -f docker/Dockerfile --pull --build-arg OP_BASE=openproject/openproject:17 -t openproject-cp:17 .
  docker compose up -d        # or recreate the all-in-one container (4.2)
  ```
  With the official Compose setup, update the other images by naming their services, for example
  `docker compose pull db cache proxy` (names as in your `docker-compose.yml`).
  To automate all this, see [19](#19-optional-unattended-updates-docker).
* **Package**: the usual procedure (`apt-get install --only-upgrade openproject` or equivalent,
  then `sudo openproject configure`) rebuilds the plugin automatically, because the custom
  Gemfile and the recompile setting are kept.

> ⚠️ Before upgrading to a **new major version** (e.g. 17 → 18), check this repository for a
> compatible release.

## 10. Uninstalling

The plugin stores nothing in its own database tables, so removing it is clean.

* **Docker**: switch back to the official image (`openproject/openproject:17` in `docker run`,
  or delete `docker-compose.override.yml` / restore the `image:` line), then
  `docker compose up -d`.
* **Package**: remove the `gem "openproject-critical_path" …` line from
  `/etc/openproject/Gemfile.custom`, then `sudo openproject configure`.
  If no other plugin needs it, you can then set `RECOMPILE_ANGULAR_ASSETS` back to `false`.

The *Critical path* module may stay listed as enabled in some projects; that is harmless.

## 11. Troubleshooting

| Symptom | What to do |
|---|---|
| The plugin is listed but there is **no checkbox** | Ctrl+F5. Make sure the module is enabled in the project. Still nothing: open an issue with your OpenProject version and a screenshot (see [CONTRIBUTING](CONTRIBUTING.md)). |
| The checkbox says **"access denied"** | Module not enabled in this project, or your role lacks *View critical path*. |
| **"Circular dependency detected"** | Some tasks follow each other in a loop (A → B → … → A). Fix the relations. |
| **"Too many computations requested"** | More than 20 computations per minute for your user. Wait one minute. |
| **No red bar** although the checkbox works | Check durations and relations. If row marks are red but bars are not, your OpenProject version draws bars differently: see [17](#17-adapting-the-plugin). |
| **Docker build finishes in ~30 seconds** | The interface was not recompiled. Use `docker/Dockerfile` from this repository. |
| Build error **`undefined class/module ActiveRecord::ConnectionAdapters::PostgreSQL::`** | Same: use `docker/Dockerfile` from this repository (it handles it). |
| Build or `configure` killed / out of memory | Free RAM: the interface compilation needs 4–6 GB. |
| **PDF not coloured** | Module disabled in that project or user without permission. Logs contain `[critical_path]`. |

## 12. FAQ

**Does it modify my projects?** No. It only reads tasks and relations.

**Can users see tasks they normally can't?** No. Each user's computation only uses the work
packages they are allowed to see.

**Why does my result differ from MS Project / Primavera?** This plugin uses dependencies and
durations only (Finish-to-Start, the only type OpenProject supports). Date constraints, deadlines
and resource levelling are not taken into account.

**Does it slow down OpenProject?** The computation is fast (linear) and its result is cached for
5 minutes, refreshed as soon as a task or relation changes. Limits protect large projects
(5,000 work packages, 20,000 relations).

**Is it compatible with OpenProject Enterprise / Cloud?** It works with self-hosted installations
(Community or Enterprise on-premises). OpenProject Cloud does not allow custom plugins.

---

## 13. How it works

```
Browser (OpenProject's Angular app)
  PluginModule ─► CriticalPathUi
     • watches the page (MutationObserver on <html> + Turbo events)
     • inserts the checkbox in the toolbar of the visible Gantt
     • GET /projects/:id/critical_path  (same-origin session cookie)
     • adds CSS classes to critical rows and bars
                    │ JSON
Rails (inside OpenProject)
  CriticalPathController#show
     • authorize (module enabled + :view_critical_path), rate limit 20/min/user
  CriticalPath::CalculationService
     • WorkPackage.visible(user) + "follows" relations, limits, Rails.cache
  CriticalPath::Cpm            ◄── pure Ruby, no Rails dependency, unit tested
     • Kahn topological sort → forward pass → backward pass → total float
  PDF: GanttBuilderPatch (prepended to OpenProject's GanttBuilder) colours the bars
```

**Algorithm.** Leaf work packages are the nodes (duration = *Duration* field). Relations on
parents are expanded to their leaves. Forward pass `ES = max(EF(pred) + lag)`, `EF = ES + d`;
backward pass `LF = min(LS(succ) − lag)`, `LS = LF − d`; total float `LS − ES`; critical when
float = 0. A parent is marked when one of its leaves is critical. Unscheduled tasks are never
critical; a cycle returns an error.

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
`403` = module disabled or missing permission · `422 {"error"}` = cycle or limits ·
`429 {"error"}` = rate limit. Times are offsets in working days, not dates.

Full details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## 14. Repository layout

| Path | Content |
|---|---|
| `lib/openproject-critical_path.rb`, `lib/open_project/critical_path*.rb` | Gem entry point, Rails engine (plugin registration, module, permission, PDF hook). |
| `lib/open_project/critical_path/patches/gantt_builder_patch.rb` | PDF Gantt export colouring. |
| `app/controllers/critical_path_controller.rb` | JSON endpoint, authorization, rate limit. |
| `app/services/critical_path/cpm.rb` | **The CPM algorithm** (plain Ruby). |
| `app/services/critical_path/calculation_service.rb` | Database loading, limits, cache. |
| `app/services/critical_path/export_highlighter.rb` | Critical ids for the PDF (permission-aware). |
| `config/routes.rb`, `config/locales/` | Route; server (`*.yml`) and interface (`js-*.yml`) translations. |
| `frontend/module/main.ts`, `frontend/module/critical-path-ui.ts` | Angular entry point; checkbox, API call, highlighting. |
| `test/cpm_test.rb` | Unit tests of the algorithm. |
| `docker/` | Dockerfile, Compose override and examples. |
| `contrib/` | Admin scripts: enable everywhere, unattended Docker updates. |
| `docs/ARCHITECTURE.md` | Design notes, coupling points, extension ideas. |

## 15. Development setup

1. Set up an OpenProject development environment by following the
   [official guide](https://www.openproject.org/docs/development/development-environment/)
   (use a 17.x branch, e.g. `release/17.9`).
2. Clone this repository next to it and declare it in OpenProject's `Gemfile.plugins`:
   ```ruby
   group :opf_plugins do
     gem "openproject-critical_path", path: "../openproject-critical_path"
   end
   ```
3. In the OpenProject directory:
   ```bash
   bundle install
   bundle exec rake openproject:plugins:register_frontend   # links frontend/module into the Angular app
   bin/dev                                                   # Rails + frontend dev servers
   ```
4. Ruby changes reload automatically; frontend changes are rebuilt by the dev server.
   Re-run `register_frontend` if you add new frontend files.

## 16. Tests and CI

```bash
ruby test/cpm_test.rb      # algorithm tests, no OpenProject needed (Ruby >= 3.2)
npx -y -p typescript@5.4.5 tsc --noEmit --strict --target es2020 --lib es2020,dom \
    frontend/module/critical-path-ui.ts                       # frontend type check
shellcheck contrib/*.sh contrib/auto-update/*.sh             # admin scripts
```

GitHub Actions ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs the same checks on
every push and pull request (actions pinned by commit SHA, read-only token).

## 17. Adapting the plugin

| To change… | Edit |
|---|---|
| CSS selectors of the Gantt (after an OpenProject upgrade) | `SELECTORS` in `frontend/module/critical-path-ui.ts` |
| Colours on screen | `ensureStyles()` in `frontend/module/critical-path-ui.ts` |
| Colours in the PDF | `CRITICAL_COLOR`, `CRITICAL_PARENT_COLOR` in `gantt_builder_patch.rb` |
| Limits, cache duration | `MAX_*`, `CACHE_TTL` in `calculation_service.rb` |
| Rate limit | `rate_limit` in `critical_path_controller.rb` |
| Algorithm (near-critical tasks, deadlines…) | `cpm.rb` + a test in `test/cpm_test.rb` |
| Texts / a new language | `config/locales/<lang>.yml` and `config/locales/js-<lang>.yml` |

**When a new OpenProject version breaks the display:** open a Gantt, press F12, inspect the
toolbar and a bar, compare with `SELECTORS` and the CSS in `ensureStyles()`, adjust, rebuild.
The server part and the PDF hook log a warning instead of failing if their hook points change.

`CriticalPath::Cpm` has no dependency on Rails: you can copy it into any Ruby project.

## 18. Install from source

In an OpenProject source checkout (production):

```bash
cat >> Gemfile.plugins <<'EOF'
group :opf_plugins do
  gem "openproject-critical_path", path: "/opt/openproject-critical_path"
end
EOF
bundle install
npm ci
RAILS_ENV=production bundle exec rake openproject:plugins:register_frontend assets:precompile
# then restart OpenProject (web and worker processes)
```

## 19. Optional: unattended updates (Docker)

For Docker **all-in-one** installations, [`contrib/auto-update/`](contrib/auto-update) provides a
script and a systemd timer that, every night:

* follows `openproject/openproject:<MAJOR>`: **minor and patch versions only**; a new major
  version only sends an alert;
* waits until a new upstream image is 3 days old (quarantine);
* rebuilds the image if OpenProject **or the plugin** changed and checks the result **before**
  stopping anything;
* takes a cold backup, deploys, checks `/health_checks/default` and **rolls back automatically**
  (image and data) on failure;
* can send an **encrypted off-site copy** of each backup (`age` + `rsync`).

```bash
sudo git clone https://github.com/duhamelbenjaminpro-byte/openproject-critical_path.git /opt/openproject-critical_path
cd /opt/openproject-critical_path
sudo install -m 750 contrib/auto-update/op-auto-update.sh /usr/local/sbin/op-auto-update.sh
sudo install -m 600 contrib/auto-update/op-auto-update.conf.example /etc/op-auto-update.conf   # then edit it
sudo op-auto-update.sh --check     # exit code 10 = an update is available
sudo op-auto-update.sh             # first run: by hand, watch /var/log/op-auto-update.log
sudo install -m 644 contrib/auto-update/op-auto-update.service contrib/auto-update/op-auto-update.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now op-auto-update.timer
```

Your `docker-compose.yml` must use `image: openproject-cp:<MAJOR>` with `pull_policy: never`.
**Test manually first and keep independent backups**: unattended updates of a production
system always carry a risk.

## 20. Security

* **Authorization**: OpenProject's standard `authorize` filter (module enabled +
  `view_critical_path`). Only `WorkPackage.visible(user)` and relations between visible work
  packages are used: nothing is disclosed that the user could not already see.
* **Injection / XSS**: no hand-written SQL; the interface is built with `textContent` (never
  `innerHTML`); the project identifier is URL-encoded; only integer ids are accepted from the server.
* **Availability**: limits (5,000 work packages, 20,000 relations), rate limiting
  (20 requests/minute/user), cache (5 minutes, invalidated on change).
* **Privacy**: logs contain ids, counters and timings only.
* **Supply chain**: no third-party dependency; the Docker build pins the base image by digest
  when used with the auto-update script; CI actions are pinned by SHA.

Report vulnerabilities privately: see [SECURITY.md](SECURITY.md).

## 21. Limitations

* Finish-to-Start dependencies only (the only type OpenProject supports).
* Date constraints of manually scheduled tasks and deadlines are ignored (no negative float).
* Computed project by project; relations to other projects are ignored.
* The interface relies on OpenProject's page structure and may need adapting after major upgrades.
* Tested on OpenProject 17.9 (Docker all-in-one). Feedback on other setups is welcome.

## 22. Contributing, license

Contributions are welcome, in English or French: see [CONTRIBUTING.md](CONTRIBUTING.md) and
the [changelog](CHANGELOG.md).

Licensed under the [GNU General Public License v3.0](LICENSE), like OpenProject.
OpenProject is a registered trademark of OpenProject GmbH; this project is independent of it.
