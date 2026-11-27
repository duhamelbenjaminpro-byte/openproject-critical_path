# Contributing

Thank you for helping! Issues and pull requests are welcome, in English or French.

## Reporting a problem

Please include:
* your OpenProject version and installation type (Docker all-in-one, Compose, DEB/RPM, source);
* what you expected and what happened;
* for UI problems: a screenshot and, if possible, the HTML of the Gantt toolbar and of one bar
  (F12 → right click → Copy → Outer HTML). **Remove any confidential project data.**
* for server problems: lines containing `[critical_path]` from the OpenProject log.

Security issues: **do not open a public issue**, see [SECURITY.md](SECURITY.md).

## Development

```bash
ruby test/cpm_test.rb
npx -p typescript@5.4.5 tsc --noEmit --strict --target es2020 --lib es2020,dom frontend/module/critical-path-ui.ts
shellcheck contrib/*.sh contrib/auto-update/*.sh
```

Guidelines:
* keep the CPM engine (`app/services/critical_path/cpm.rb`) free of Rails dependencies and add a
  test for every behaviour change;
* keep every OpenProject markup assumption inside `SELECTORS` (frontend);
* never use `innerHTML` with dynamic data, never bypass `WorkPackage.visible`;
* comment the *why*, not only the *what*;
* update `CHANGELOG.md`, and both READMEs when behaviour or installation changes.

By contributing you agree that your contribution is licensed under the GPL-3.0.
