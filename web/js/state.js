// Application state: one object, mirrored in the URL hash so any view is a link.
// Keys and formats are documented in docs/session-format.md (the "state" object).

export const DEFAULTS = {
  ds: '',                 // dataset name, e.g. "uwnd.200.NCEP"
  box: [40, 50, 270, 285],// analysis box [lat0, lat1, lon0, lon1] (lon may exceed 360 across the seam)
  mapzoom: null,          // null = full; else [lat0, lat1, lon0, lon1] (ll) or [radius] (polar)
  lonc: 180,              // longitude at the map centre
  proj: 'll',             // 'll' | 'np' | 'sp'
  pedge: 20,              // polar views: outer latitude (degrees from equator, positive)
  int: [181, 41],         // interval [centre day (0 = Jan 1), span in days], as IDL's dates
  tszoom: null,           // null = full year; else [day0, day1] (day1 may exceed 365 across year end)
  t0: 0,                  // first day shown on time axes
  disp: 'mean',
  nharm: 2,
  kind: 'rise', band: [25, 140], sig: 0.8, bg: 'white',
  tab: 'lattime',
  tfield: 'total',        // lat-time / lon-time field: 'total' | 'dev' (HF: data minus the harmonic fit)
  efield: 'dev',          // EOF field: 'dev' | 'total'
  emode: 1,               // EOF mode shown (1-3)
  ifield: 'dev',          // Interannual field: 'dev' (data minus the climatological fit) | 'total'
  ismooth: 1,             // Interannual display smoothing: running-mean width in days (1 = none)
  icomp: 'zero',          // Interannual bars: 'zero' (interval mean) | 'before' | 'after' (interval minus that span)
  iyears: null,           // Interannual years for the statistics [first, last]; null = all
};

const ARRAY_KEYS = new Set(['box', 'mapzoom', 'int', 'tszoom', 'band', 'iyears']);
const NUM_KEYS = new Set(['lonc', 'pedge', 't0', 'nharm', 'sig', 'emode', 'ismooth']);

export function parseHash(hash) {
  const out = {};
  const h = (hash || '').replace(/^#/, '');
  for (const part of h.split('&')) {
    if (!part) continue;
    const i = part.indexOf('=');
    const k = decodeURIComponent(i < 0 ? part : part.slice(0, i));
    const v = i < 0 ? '' : decodeURIComponent(part.slice(i + 1));
    if (!(k in DEFAULTS) && k !== 's') continue;
    if (ARRAY_KEYS.has(k)) out[k] = v === '' ? null : v.split(',').map(Number);
    else if (NUM_KEYS.has(k)) out[k] = Number(v);
    else out[k] = v;
  }
  return out;
}

export function toHash(state) {
  const parts = [];
  for (const k of Object.keys(DEFAULTS)) {
    const v = state[k];
    if (v === undefined || v === null || JSON.stringify(v) === JSON.stringify(DEFAULTS[k])) {
      if (k !== 'ds') continue;
    }
    const s = Array.isArray(v) ? v.map(fmt).join(',') : String(v ?? '');
    parts.push(`${k}=${encodeURIComponent(s)}`);
  }
  return '#' + parts.join('&');
}

function fmt(x) { return Number.isInteger(x) ? String(x) : String(+x.toFixed(4)); }

export class State {
  constructor() {
    this.s = { ...DEFAULTS, ...parseHash(location.hash) };
    this.listeners = [];
    window.addEventListener('hashchange', () => {
      if (location.hash === this._lastHash) return;
      const next = { ...DEFAULTS, ...parseHash(location.hash) };
      const changed = Object.keys(next).filter((k) => JSON.stringify(next[k]) !== JSON.stringify(this.s[k]));
      this.s = next;
      if (changed.length) this.emit(changed);
    });
  }
  get(k) { return this.s[k]; }
  get all() { return { ...this.s }; }
  // set({key: value, ...}); emits the list of keys that actually changed
  set(patch) {
    const changed = [];
    for (const [k, v] of Object.entries(patch)) {
      if (JSON.stringify(this.s[k]) !== JSON.stringify(v)) { this.s[k] = v; changed.push(k); }
    }
    if (!changed.length) return;
    this._lastHash = toHash(this.s);
    history.replaceState(null, '', this._lastHash);
    this.emit(changed);
  }
  on(fn) { this.listeners.push(fn); }
  emit(changed) { for (const fn of this.listeners) fn(changed, this.s); }
}

// Day helpers (periodic 365-day year, 0 = Jan 1)
export const NDAYS = 365;
export const wrapDay = (d) => ((Math.round(d) % NDAYS) + NDAYS) % NDAYS;
export function intervalDays([centre, span]) {
  const n = Math.max(1, Math.round(span));
  const start = Math.round(centre - (n - 1) / 2);
  return Array.from({ length: n }, (_, i) => wrapDay(start + i));
}
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const MDAYS = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
export function dayLabel(d) {
  d = wrapDay(d);
  let m = 0;
  while (d >= MDAYS[m]) { d -= MDAYS[m]; m++; }
  return `${d + 1} ${MONTHS[m]}`;
}
export const MONTH_STARTS = MDAYS.reduce((acc, n, i) => (acc.push(i ? acc[i - 1] + MDAYS[i - 1] : 0), acc), []);
export const MONTH_NAMES = MONTHS;
