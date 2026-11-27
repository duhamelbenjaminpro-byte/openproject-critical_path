//-- copyright
// openproject-critical_path — Critical Path Method for OpenProject
// Copyright (C) 2026 the openproject-critical_path contributors
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 3.
// See the LICENSE file for details.
//++

import { Injector, NgModule, NgZone } from '@angular/core';
import { CriticalPathUi } from './critical-path-ui';

/**
 * Plugin entry point.
 *
 * At build time, "rake openproject:plugins:register_frontend" links this folder
 * into frontend/src/app/features/plugins/linked/ and imports PluginModule in
 * linked-plugins.module.ts. The constructor therefore runs once when the
 * OpenProject Angular application starts.
 *
 * The UI runs OUTSIDE the Angular zone: its MutationObserver must not trigger
 * Angular change detection for the whole application on every DOM change.
 */
@NgModule({})
export class PluginModule {
  constructor(injector:Injector) {
    const zone = injector.get(NgZone);
    zone.runOutsideAngular(() => new CriticalPathUi().start());
  }
}
