# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project
uses [Semantic Versioning](https://semver.org/).

## [1.1.0] - 2026-11-27

### Fixed
- The Gantt toggle sometimes required one or more page reloads to appear:
  - it could be inserted into a hidden toolbar (first `ul.toolbar-items` of the page);
  - Turbo Drive replaces `<body>` on navigation, which disconnected the observer;
  - Turbo could drop the injected `<style>` element.
  The toolbar is now searched from the timeline upwards (visible only), the observer watches
  `<html>`, Turbo events trigger a re-check, styles are re-injected, and a 15 s warm-up covers
  late layouts.

### Added
- Per-user rate limiting of the API (20 computations/minute) and result caching (5 min,
  invalidated on any work package or relation change).
- Pure-Ruby CPM engine `CriticalPath::Cpm` with unit tests (`test/cpm_test.rb`).
- `docker/` (Dockerfile building from the repository, compose and `.env` examples).
- `contrib/enable-everywhere.sh` (Docker and DEB/RPM) – excludes builtin roles.
- `contrib/auto-update/` – unattended minor updates with quarantine, rollback and optional
  encrypted off-site backups.
- Documentation (README in English and French, architecture), CI workflow.

## [1.0.0] - 2026-11-13

### Added
- First version: Gantt toggle, CPM computation (hierarchies, lags, cycle detection),
  highlighting, project duration, PDF Gantt export colouring, English and French locales.
