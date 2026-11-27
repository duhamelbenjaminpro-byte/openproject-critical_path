# Architecture

This document explains how the plugin is built, so that you can adapt it to your
environment or to a newer OpenProject version.

## Overview

```
┌──────────────────────── Browser (OpenProject Angular app) ─────────────────────────┐
│ PluginModule (frontend/module/main.ts) – linked into the Angular build             │
│  └─ CriticalPathUi (frontend/module/critical-path-ui.ts)                            │
│      ├─ MutationObserver on <html> + Turbo events → detects the Gantt timeline     │
│      ├─ inserts the "Show critical path" checkbox in the timeline's toolbar        │
│      ├─ GET /projects/:id/critical_path   (session cookie, same origin)            │
│      └─ adds/removes CSS classes on rows and bars                                  │
└────────────────────────────────────────┬───────────────────────────────────────────┘
                                         │ JSON { project_duration, critical_ids, ... }
┌────────────────────────────────────────▼───────────────────────────────────────────┐
│ Rails (OpenProject)                                                                │
│  CriticalPathController#show (app/controllers)                                     │
│   ├─ find_project_by_project_id + authorize   (module + :view_critical_path)       │
│   ├─ rate_limit 20/min/user                                                        │
│   └─ CriticalPath::CalculationService (app/services)                               │
│        ├─ WorkPackage.visible(user) + "follows" relations (both ends visible)      │
│        ├─ Rails.cache (5 min, key = project + user + data fingerprint)             │
│        └─ CriticalPath::Cpm  ← pure Ruby CPM engine (no Rails dependency)          │
│                                                                                    │
│  PDF export: Patches::GanttBuilderPatch (lib/) prepended to                        │
│   Exports::PDF::Components::Gantt::GanttBuilder                                    │
│   └─ CriticalPath::ExportHighlighter → CalculationService → colours per id         │
└────────────────────────────────────────────────────────────────────────────────────┘
```

## File map

| File | Role |
|---|---|
| `openproject-critical_path.gemspec` | Gem definition (no runtime dependency). |
| `lib/openproject-critical_path.rb` | Entry point loaded by Bundler. |
| `lib/open_project/critical_path.rb` | Namespace + version. |
| `lib/open_project/critical_path/engine.rb` | Rails engine: plugin registration, project module, permission, PDF patch. |
| `lib/open_project/critical_path/patches/gantt_builder_patch.rb` | Colours the PDF Gantt export. |
| `config/routes.rb` | `GET /projects/:project_id/critical_path`. |
| `app/controllers/critical_path_controller.rb` | Authorization, rate limit, JSON rendering. |
| `app/services/critical_path/calculation_service.rb` | Loads data, caching, limits, calls the engine. |
| `app/services/critical_path/cpm.rb` | **CPM algorithm**, plain Ruby. |
| `app/services/critical_path/export_highlighter.rb` | Critical ids for the PDF export (permission aware, never raises). |
| `config/locales/{en,fr}.yml` | Server-side strings (module, permission, errors). |
| `config/locales/js-{en,fr}.yml` | Frontend strings. |
| `frontend/module/main.ts` | Angular `PluginModule` (entry point of the frontend). |
| `frontend/module/critical-path-ui.ts` | Toggle, API call, highlighting. |
| `test/cpm_test.rb` | Unit tests of the engine. |
| `docker/` | Dockerfile + examples for Docker installations. |
| `contrib/` | Optional operations scripts (activation everywhere, unattended updates). |

## How OpenProject loads the plugin

1. `Gemfile.plugins` (Docker / source) or `Gemfile.custom` (packages) declares the gem in the
   `:opf_plugins` group.
2. Bundler requires `lib/openproject-critical_path.rb`, which loads the engine.
3. `OpenProject::Plugins::ActsAsOpEngine` registers the plugin, its routes (prepended to the
   application's), its locales, and adds `lib/` to the autoload paths (Zeitwerk).
4. `rake openproject:plugins:register_frontend` links `frontend/module/` into
   `frontend/src/app/features/plugins/linked/openproject-critical_path/` and imports
   `PluginModule` in `linked-plugins.module.ts`. **This is why the Angular frontend must be
   recompiled after installing the plugin.**

## API

`GET /projects/:project_id/critical_path` → `200 application/json`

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

Errors: `403` (module disabled / no permission), `422 {"error": "..."}` (cycle, limits),
`429 {"error": "..."}` (rate limit).

`project_duration`, `es`, `ef`, `ls`, `lf` are offsets in **working days** from the start of
the network (not calendar dates).

## Frontend: coupling with OpenProject's markup

OpenProject offers no extension point for the Gantt toolbar. The frontend therefore works on
the rendered DOM, and all the assumptions are in `SELECTORS`:

| Selector | Used for |
|---|---|
| `timeline` | Detect that a Gantt is displayed. |
| `toolbar` | Where the checkbox is inserted – the **visible** toolbar closest to the timeline. |
| `timelineCell` + `TIMELINE_ID_RE` | Find each bar and its work package id (`wp-row-<id>-timeline`). |
| `tableRow` | Mark the table rows (`data-work-package-id`). |

Robustness choices (learned on OpenProject 17):

* **Turbo Drive replaces `<body>`** on navigation: the observer watches `<html>`, and Turbo
  events (`turbo:load`, `turbo:render`, `turbo:frame-load`) trigger a re-check.
* **Several `ul.toolbar-items` may exist**, some hidden: the toolbar is searched from the
  timeline upwards and must be visible; the checkbox is moved if it ended up elsewhere.
* **Turbo may remove `<style>` elements** it did not render: styles are re-injected when missing.
* A 15 s **warm-up** re-checks the page every 500 ms after a load, for layouts that become
  visible without DOM mutation.
* The UI runs **outside the Angular zone** to avoid triggering change detection on every
  DOM mutation; DOM changes are coalesced to one sync per animation frame.

When upgrading OpenProject, if the toggle or colours disappear: open the Gantt, press F12,
inspect the toolbar and a bar, and adapt `SELECTORS` / the CSS in `ensureStyles()`.

## PDF export

`GanttBuilderPatch` is prepended to OpenProject's `GanttBuilder`:

* `build(work_packages, id_wp_meta_map, query)` computes the map of critical ids once per export;
* `wp_type_color(work_package)` returns red/light red for critical ids, otherwise the type colour.

If the class is renamed in a future version, the engine logs a warning and the rest of the
plugin keeps working.

## Extending the algorithm

`CriticalPath::Cpm` takes plain hashes and returns the float of every task, so common
extensions are easy:

* **Near-critical tasks**: select `tasks` with `total_float <= N` in `build_payload`.
* **Project deadline**: initialise the backward pass with the deadline instead of the computed
  end to get negative floats.
* **Calendar dates**: convert ES/EF offsets with OpenProject's working-days calendar.

Add a test in `test/cpm_test.rb` for every change.
