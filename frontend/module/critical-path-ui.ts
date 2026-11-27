//-- copyright
// openproject-critical_path — Critical Path Method for OpenProject
// Copyright (C) 2026 the openproject-critical_path contributors
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 3.
// See the LICENSE file for details.
//++

/**
 * Critical path toggle for the OpenProject Gantt view.
 *
 * OpenProject offers no extension point to add a button to the Gantt toolbar,
 * so this module works on the rendered DOM:
 *
 *   1. it watches the page (MutationObserver + Turbo events) and detects when a
 *      Gantt timeline is displayed;
 *   2. it inserts a checkbox in the toolbar that belongs to that timeline;
 *   3. when checked, it calls GET /projects/:id/critical_path (cookie session)
 *      and adds CSS classes to the critical rows and bars.
 *
 * Everything that depends on OpenProject's markup is grouped in SELECTORS:
 * if a future OpenProject version renames a CSS class, adapt it there.
 *
 * Security: the DOM is built with createElement/textContent only (no innerHTML),
 * the project identifier is URL-encoded, and only integer ids from the server
 * response are used.
 */

// ---------------------------------------------------------------------------
// Coupling points with OpenProject's markup (checked on OpenProject 17.9)
// ---------------------------------------------------------------------------
const SELECTORS = {
  /** Container of the Gantt timeline (right side of the split view). */
  timeline: '.wp-table-timeline--container, .work-packages-tabletimeline--timeline-side',
  /** Toolbar button list of the work package view. */
  toolbar: 'ul.toolbar-items',
  /** Timeline cells carry a class "wp-row-<id>-timeline". */
  timelineCell: '[class*="wp-row-"][class*="-timeline"]',
  /** Table rows carry data-work-package-id. */
  tableRow: 'tr[data-work-package-id]',
};
const TIMELINE_ID_RE = /\bwp-row-(\d+)-timeline\b/;

const CLS_CRITICAL = 'op-cp--critical';
const CLS_CRITICAL_PARENT = 'op-cp--critical-parent';
const TOGGLE_ID = 'op-critical-path-toggle';
const ITEM_ID = `${TOGGLE_ID}-item`;
const STYLE_ID = 'op-cp-styles';
const STORAGE_KEY = 'op-critical-path:enabled';

/** After a page (re)load, re-check the DOM for this long, in case of late rendering. */
const WARMUP_MS = 15_000;
const WARMUP_STEP_MS = 500;
/** Delay before recomputing after a bar was dragged in the timeline. */
const REFETCH_DELAY_MS = 1_500;

interface CriticalPathResponse {
  project_duration:number;
  critical_ids:unknown[];
  critical_parent_ids:unknown[];
}

type I18nLike = { t(key:string, opts?:Record<string, unknown>):string };

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/**
 * Translation with %{var} interpolation. Falls back to the given default text
 * when OpenProject's I18n is unavailable or the key is missing, so the UI never
 * shows "[missing ...]".
 */
function t(key:string, fallback:string, vars:Record<string, string> = {}):string {
  const interpolate = (text:string) =>
    Object.entries(vars).reduce((acc, [name, value]) => acc.split(`%{${name}}`).join(value), text);
  try {
    const i18n = (window as unknown as { I18n?:I18nLike }).I18n;
    const out = i18n ? i18n.t(`js.critical_path.${key}`, { defaultValue: fallback, ...vars }) : fallback;
    return (typeof out !== 'string' || out.includes('[missing')) ? interpolate(fallback) : interpolate(out);
  } catch {
    return interpolate(fallback);
  }
}

/** Per-browser preference (convenience only, never security relevant). */
function readPref():boolean {
  try { return window.localStorage.getItem(STORAGE_KEY) === '1'; } catch { return false; }
}
function writePref(value:boolean):void {
  try { window.localStorage.setItem(STORAGE_KEY, value ? '1' : '0'); } catch { /* storage unavailable */ }
}

/** Relative URL root when OpenProject is served under a sub-path. */
function basePath():string {
  const meta = document.querySelector<HTMLMetaElement>('meta[name="app_base_path"]');
  return (meta?.content || '').replace(/\/+$/, '');
}

function currentProjectIdentifier():string|null {
  const meta = document.querySelector<HTMLMetaElement>('meta[name="current_project"]');
  const fromMeta = meta?.dataset.projectIdentifier;
  if (fromMeta) { return fromMeta; }
  const match = /\/projects\/([^/?#]+)/.exec(window.location.pathname);
  return match ? decodeURIComponent(match[1]) : null;
}

/** Only integer ids are accepted: protects against a malformed response. */
function toIdSet(values:unknown):Set<string> {
  if (!Array.isArray(values)) { return new Set(); }
  return new Set(values.filter((v) => Number.isInteger(v)).map(String));
}

/** True when the element is rendered (not display:none, not detached). */
function isVisible(element:Element):boolean {
  return element.isConnected && element.getClientRects().length > 0;
}

/** First visible Gantt timeline of the page, if any. */
function findTimeline():Element|null {
  return Array.from(document.querySelectorAll(SELECTORS.timeline)).find(isVisible) || null;
}

/**
 * The toolbar that belongs to the given timeline: walk up from the timeline and
 * take the first VISIBLE toolbar found in the closest ancestor.
 * (Picking the first toolbar of the document could select a hidden or unrelated
 * toolbar, which made the toggle "disappear" until the page was reloaded.)
 */
function findToolbarFor(timeline:Element):Element|null {
  for (let node = timeline.parentElement; node; node = node.parentElement) {
    const toolbar = Array.from(node.querySelectorAll(SELECTORS.toolbar)).find(isVisible);
    if (toolbar) { return toolbar; }
  }
  return null;
}

// ---------------------------------------------------------------------------
// UI controller
// ---------------------------------------------------------------------------
export class CriticalPathUi {
  private enabled = readPref();
  private critical = new Set<string>();
  private criticalParents = new Set<string>();
  /** Project whose result is currently loaded (null = must (re)load). */
  private loadedFor:string|null = null;
  /** Incremented on each request: late responses of older requests are ignored. */
  private requestSeq = 0;
  private frameScheduled = false;
  private refetchTimer:number|undefined;
  private warmupTimer:number|undefined;

  start():void {
    // Observe <html>, not <body>: Turbo Drive REPLACES the <body> element when
    // navigating, which would silently disconnect an observer attached to it.
    new MutationObserver(() => this.schedule())
      .observe(document.documentElement, { childList: true, subtree: true });

    // Turbo navigation events: reset and re-check after each page change.
    ['turbo:load', 'turbo:render', 'turbo:frame-load'].forEach((name) =>
      document.addEventListener(name, () => this.onNavigation()));
    window.addEventListener('popstate', () => this.onNavigation());

    // After a bar is dragged/resized in the timeline, durations may have changed.
    document.addEventListener('mouseup', (event) => {
      const target = event.target as Element|null;
      if (this.enabled && target?.closest?.(SELECTORS.timeline)) { this.scheduleRefetch(); }
    });

    this.warmup();
  }

  /** Coalesces any number of DOM changes into one sync per animation frame. */
  private schedule():void {
    if (this.frameScheduled) { return; }
    this.frameScheduled = true;
    requestAnimationFrame(() => {
      this.frameScheduled = false;
      this.sync();
    });
  }

  /**
   * Safety net for the first seconds after a page load: re-check periodically
   * in case the toolbar becomes visible without a DOM mutation (CSS/layout only).
   */
  private warmup():void {
    window.clearInterval(this.warmupTimer);
    const deadline = Date.now() + WARMUP_MS;
    this.schedule();
    this.warmupTimer = window.setInterval(() => {
      this.schedule();
      if (Date.now() > deadline) { window.clearInterval(this.warmupTimer); }
    }, WARMUP_STEP_MS);
  }

  private onNavigation():void {
    this.loadedFor = null; // data may have changed on the new page
    this.warmup();
  }

  private scheduleRefetch():void {
    window.clearTimeout(this.refetchTimer);
    this.refetchTimer = window.setTimeout(() => {
      this.loadedFor = null;
      this.schedule();
    }, REFETCH_DELAY_MS);
  }

  /** Idempotent: brings the page in line with the current state. */
  private sync():void {
    const timeline = findTimeline();
    const project = currentProjectIdentifier();
    if (!timeline || !project) {
      // Not on a Gantt view: remove the toggle only if no timeline exists at all
      // (a timeline that is just not rendered yet must not cause flickering).
      if (!document.querySelector(SELECTORS.timeline)) { document.getElementById(ITEM_ID)?.remove(); }
      return;
    }

    this.ensureStyles(); // Turbo may drop <style> elements it did not render itself
    this.ensureToggle(timeline);
    if (this.enabled && this.loadedFor !== project) { void this.load(project); }
    this.applyHighlight();
  }

  // ------------------------------------------------------------------ toggle

  private ensureToggle(timeline:Element):void {
    const toolbar = findToolbarFor(timeline);
    if (!toolbar) { return; } // toolbar not rendered yet: next sync will retry

    let item = document.getElementById(ITEM_ID);
    if (item && item.parentElement === toolbar) { return; } // already in place

    // Either create it, or MOVE it from a stale/hidden toolbar to the right one.
    item = item || this.createToggleItem();
    toolbar.prepend(item);
  }

  private createToggleItem():HTMLElement {
    const item = document.createElement('li');
    item.id = ITEM_ID;
    item.className = 'toolbar-item op-cp-toolbar-item';

    const label = document.createElement('label');
    label.className = 'op-cp-toggle';

    const input = document.createElement('input');
    input.type = 'checkbox';
    input.id = TOGGLE_ID;
    input.checked = this.enabled;
    input.addEventListener('change', () => this.onToggle(input.checked));

    const text = document.createElement('span');
    text.textContent = t('toggle_label', 'Show critical path');

    const status = document.createElement('span');
    status.className = 'op-cp-status';
    status.setAttribute('aria-live', 'polite');

    label.append(input, text, status);
    item.append(label);
    return item;
  }

  private setStatus(state:'idle'|'loading'|'ok'|'error', message = ''):void {
    const element = document.querySelector<HTMLElement>(`#${ITEM_ID} .op-cp-status`);
    if (!element) { return; }
    element.dataset.state = state;
    element.textContent = message ? ` (${message})` : '';
  }

  private onToggle(checked:boolean):void {
    this.enabled = checked;
    writePref(checked);
    if (checked) {
      this.loadedFor = null;
      this.schedule();
    } else {
      this.requestSeq++; // ignore a request still in flight
      this.critical.clear();
      this.criticalParents.clear();
      this.setStatus('idle');
      this.applyHighlight(); // back to the original colours
    }
  }

  // -------------------------------------------------------------------- data

  private async load(project:string):Promise<void> {
    const seq = ++this.requestSeq;
    this.loadedFor = project;
    this.setStatus('loading', t('loading', 'computing…'));

    try {
      const response = await fetch(
        `${basePath()}/projects/${encodeURIComponent(project)}/critical_path`,
        { credentials: 'same-origin', headers: { Accept: 'application/json' } },
      );
      if (seq !== this.requestSeq) { return; }

      if (!response.ok) {
        let message = t('error', 'computation error');
        if (response.status === 403) {
          message = t('forbidden', 'access denied (module or permission missing)');
        } else if (response.status === 422 || response.status === 429) {
          const body = await response.json().catch(() => null) as { error?:unknown }|null;
          if (body && typeof body.error === 'string') { message = body.error; }
        }
        throw new Error(message);
      }

      const data = await response.json() as CriticalPathResponse;
      if (seq !== this.requestSeq) { return; }
      this.critical = toIdSet(data.critical_ids);
      this.criticalParents = toIdSet(data.critical_parent_ids);
      const days = Number.isFinite(data.project_duration) ? String(data.project_duration) : '?';
      this.setStatus('ok', t('duration', 'duration: %{count} working days', { count: days }));
    } catch (error) {
      if (seq !== this.requestSeq) { return; }
      this.critical.clear();
      this.criticalParents.clear();
      // loadedFor is NOT reset: otherwise every DOM mutation would retry the
      // request. Unchecking/rechecking the box retries.
      this.setStatus('error', error instanceof Error ? error.message : t('error', 'computation error'));
    }
    this.applyHighlight();
  }

  // ------------------------------------------------------------- highlighting

  /** Adds/removes the CSS classes. Class changes do not trigger the observer
   *  (it only watches childList), so this cannot loop. */
  private applyHighlight():void {
    const on = this.enabled;

    document.querySelectorAll<HTMLElement>(SELECTORS.timelineCell).forEach((cell) => {
      const match = TIMELINE_ID_RE.exec(cell.className);
      if (!match) { return; }
      cell.classList.toggle(CLS_CRITICAL, on && this.critical.has(match[1]));
      cell.classList.toggle(CLS_CRITICAL_PARENT, on && this.criticalParents.has(match[1]));
    });

    document.querySelectorAll<HTMLElement>(SELECTORS.tableRow).forEach((row) => {
      const id = row.dataset.workPackageId || '';
      row.classList.toggle(CLS_CRITICAL, on && this.critical.has(id));
      row.classList.toggle(CLS_CRITICAL_PARENT, on && this.criticalParents.has(id));
    });
  }

  private ensureStyles():void {
    if (document.getElementById(STYLE_ID)) { return; }
    const style = document.createElement('style');
    style.id = STYLE_ID;
    style.textContent = `
      .op-cp-toolbar-item .op-cp-toggle { display:flex; align-items:center; gap:.4rem; cursor:pointer; white-space:nowrap; }
      .op-cp-status[data-state="error"] { color:#c62828; }
      .op-cp-status[data-state="loading"] { opacity:.7; }

      /* Critical tasks: the visible colour of a bar is carried by a child element
         (type colour), so both the container and its background children are
         painted, plus an outline that stays visible in every case. */
      .${CLS_CRITICAL} .timeline-element:not(.milestone) {
        outline:2px solid #b71c1c !important; outline-offset:1px;
      }
      .${CLS_CRITICAL} .timeline-element:not(.milestone),
      .${CLS_CRITICAL} .timeline-element:not(.milestone) .bar,
      .${CLS_CRITICAL} .timeline-element:not(.milestone)[class*="__hl_background"],
      .${CLS_CRITICAL} .timeline-element:not(.milestone) [class*="__hl_background"] {
        background-color:#e53935 !important; background-image:none !important;
      }
      .${CLS_CRITICAL} .timeline-element.milestone .diamond {
        background-color:#e53935 !important; border-color:#b71c1c !important;
      }

      /* Summary work packages (parents) containing a critical task: outline only. */
      .${CLS_CRITICAL_PARENT} .timeline-element { outline:2px solid #e53935; outline-offset:1px; }

      /* Table side: red marker on the left of the row. */
      tr.${CLS_CRITICAL} td:first-child { box-shadow: inset 4px 0 0 #e53935; }
      tr.${CLS_CRITICAL_PARENT} td:first-child { box-shadow: inset 4px 0 0 rgba(229,57,53,.45); }
    `;
    document.head.appendChild(style);
  }
}
