// ACE web app entry point: load sources, build controls and views, react to state.
import { State } from './state.js';
import { Library } from './data.js';
import { MapView, latLabel, lonLabel } from './views/mapView.js';
import { robustRange } from './views/colormaps.js';
import { displayById } from './displays.js';
import { initControls } from './ui/controls.js';
import { initDividers } from './ui/resize.js';
import { initTabs } from './tabs.js';
import { fetchJSON } from './zarr.js';
import { SeriesView } from './views/seriesView.js';
import { WaveletView } from './views/waveletView.js';
import { dayLabel, parseHash } from './state.js';
import { initSessions } from './ui/sessions.js';
import { initAbout } from './ui/about.js';
import { initFigures } from './figure/figure.js';

const $ = (id) => document.getElementById(id);
const status = (msg, err) => { const s = $('status'); s.textContent = msg; s.className = err ? 'error' : 'muted'; };

async function main() {
  // before State rewrites the URL: did the visitor arrive through a link, and did it name a session?
  const h = parseHash(location.hash);
  const arrivedWithHash = Object.keys(h).length > 0;
  const initialRef = h.s || null;
  const shortLink = !!h.s && Object.keys(h).length === 1;   // #s=lib:path alone: open that session's view
  const state = new State();
  initDividers($('layout'));

  status('loading catalog…');
  const lib = await new Library().load('config.json');
  const names = lib.names();
  if (!names.length) {
    const why = lib.sources.map((s) => `${s.name}: ${s.ok ? 'empty' : s.error}`).join('; ');
    status(`No datasets found (${why})`, true);
    return;
  }
  if (!state.get('ds') || !lib.entry(state.get('ds'))) {
    const want = state.get('ds');
    state.set({ ds: names.includes('uwnd.200.NCEP') ? 'uwnd.200.NCEP' : names[0] });
    if (want) status(`Dataset ${want} is not in the available sources; showing ${state.get('ds')}.`, true);
  }
  initControls(lib, state);
  const sessions = initSessions(state, lib, { arrivedWithHash, initialRef, shortLink, status });
  initAbout(lib);

  const readout = $('map-readout');
  const map = new MapView($('map'), {
    onBox: (box) => state.set({ box }),
    onZoom: (z) => state.set({ mapzoom: z }),
    onHover: (h) => {
      if (!h) { readout.textContent = 'Drag on the map to choose a box · shift-drag or wheel to zoom · double-click to zoom out'; return; }
      if (h.text != null) { readout.textContent = `${latLabel(+h.lat.toFixed(1))}, ${lonLabel(+h.lon.toFixed(1))}:  ${h.text}`; return; }
      const v = h.value === h.value ? `${+h.value.toPrecision(4)} ${h.units || ''}` : 'no data';
      readout.textContent = `${latLabel(+h.lat.toFixed(1))}, ${lonLabel(+h.lon.toFixed(1))}:  ${v}`;
    },
  });
  const coast = fetchJSON('data/coast110.json').then((c) => c.lines).catch(() => null);
  coast.then((lines) => lines && map.setCoast(lines));

  let token = 0;
  let lastMap = null;          // last scalar map, so a zoom can rescale its colours without recomputing
  // Colour range from the cells in view: a zoomed map gets its own contrast.
  function visibleField(ds, field, st) {
    const z = st.mapzoom;
    if (st.proj !== 'll' || !z || z.length !== 4) return field;
    const { lats, lons } = ds.boxCells(z);
    if (!lats.length || !lons.length) return field;
    const out = [];
    for (const j of lats) for (const i of lons) out.push(field[j * ds.nlon + i]);
    return out;
  }
  function drawScalarMap() {
    const { ds, disp, res } = lastMap, st = state.all;
    let [vmin, vmax] = disp.range || robustRange(visibleField(ds, res.field, st));
    if (disp.symmetric) { const m = Math.max(Math.abs(vmin), Math.abs(vmax)); vmin = -m; vmax = m; }
    map.setData({ ds, field: res.field, cmap: disp.cmap, vmin, vmax, title: res.title, units: res.units });
  }
  async function refreshMap() {
    const my = ++token;
    const st = state.all;
    try {
      status('loading…');
      const ds = await lib.dataset(st.ds);
      const disp = displayById(st.disp);
      const res = await disp.compute(ds, st);
      if (my !== token) return;              // a newer request superseded this one
      if (disp.kind2d) {
        lastMap = null;
        map.setData({ ds, kind2d: true, ...res });
        status(`${ds.name} · ${res.count} cells with events · ${lib.byName.get(ds.name).source.name}`);
        return;
      }
      lastMap = { ds, disp, res };
      drawScalarMap();
      status(`${ds.name} · ${ds.nlat}×${ds.nlon} · ${lib.byName.get(ds.name).source.name}`);
    } catch (e) {
      if (my === token) status(String(e.message || e), true);
      console.error(e);
    }
  }

  // ---------------------------------------------------------------- box analysis
  const tsReadout = $('ts-readout');
  const tsHint = tsReadout.textContent;
  const timeCallbacks = {
    onInterval: (int) => state.set({ int }),
    onZoom: (z) => state.set({ tszoom: z }),
  };
  const series = new SeriesView($('series'), {
    ...timeCallbacks,
    onHover: (h) => {
      tsReadout.textContent = !h ? tsHint
        : `${dayLabel(h.day)} (day ${h.day}):  box mean ${fmt(h.value)} · fit ${fmt(h.fit)} ${h.units || ''}`;
    },
  });
  const wavelet = new WaveletView($('wavelet'), {
    ...timeCallbacks,
    onHover: (h) => {
      if (!h) { tsReadout.textContent = tsHint; return; }
      let s = `${dayLabel(h.day)} · period ${h.period.toFixed(1)} d · |W| ${fmt(h.absW)}`;
      if (h.peak) s += `  ·  ${h.event} peak: ${dayLabel(h.peak.day)}, period ${h.peak.period.toFixed(1)} d, amp ${fmt(h.peak.amp)}, I_sig ${h.peak.sig.toFixed(3)}`;
      tsReadout.textContent = s;
    },
  });
  const worker = new Worker(new URL('./analysis/worker.js', import.meta.url), { type: 'module' });
  let boxToken = 0;
  const pending = new Map();
  worker.onmessage = (e) => { const f = pending.get(e.data.id); pending.delete(e.data.id); f?.(e.data); };
  const runAnalysis = (seriesArr, nharm) => new Promise((resolve) => {
    const id = ++boxToken; pending.set(id, resolve);
    worker.postMessage({ id, series: Array.from(seriesArr), nharm });
  });

  const runEOF = (msg) => new Promise((resolve) => {
    const id = ++boxToken; pending.set(id, resolve);
    worker.postMessage({ id, job: 'eof', ...msg });
  });
  const tabs = initTabs($('tabbar'), $('tabbody'), state, { dataset: () => lib.dataset(state.get('ds')), lib, runEOF, coast, timeCallbacks });
  const figures = initFigures({ state, lib, config: lib.config || {}, views: { map, series, wavelet },
    currentTab: () => tabs.current(), currentSession: () => sessions.current() });
  $('btn-figure').addEventListener('click', () => figures.open());
  window.ace = { state, figures };        // for scripting and tests from the console

  let boxReq = 0;
  async function refreshBox() {
    const my = ++boxReq;
    const st = state.all;
    try {
      const ds = await lib.dataset(st.ds);
      const box = st.box;
      const { series: y, ncells, lats, lons } = await ds.boxSeries(box);
      const r = await runAnalysis(y, st.nharm);
      if (my !== boxReq) return;
      if (r.error) { series.setMessage(`Cannot analyse this box: ${r.error}`); wavelet.setData(null); return; }
      const title = `Box ${latLabel(box[0])}–${latLabel(box[1])}, ${lonLabel(box[2])}–${lonLabel(box[3])} · ${ncells} cell${ncells > 1 ? 's' : ''}`;
      series.setData({ series: y, fit: r.fit, resid: r.resid, coeffs: r.coeffs, nharm: st.nharm, units: ds.units, title });
      wavelet.setData(r);
      wavelet.setNote('');
      // one-cell self-check: the box analysis must reproduce the stored survey
      if (ncells === 1 && st.nharm === 2) {
        const stored = await ds.pixelPeaks(lats[0], lons[0]);
        if (my !== boxReq) return;
        const key = (p) => `${p.kind}|${(+p.period).toFixed(2)}|${p.day}`;
        const a = new Set(r.peaks.map(key)), b = new Set(stored.map(key));
        const same = a.size === b.size && [...a].every((k) => b.has(k));
        wavelet.setNote(same ? `✓ one-cell box reproduces the stored survey (${b.size} peaks)`
          : `✗ differs from the stored survey (${a.size} vs ${b.size} peaks)`);
      }
    } catch (e) {
      if (my === boxReq) series.setMessage(String(e.message || e));
      console.error(e);
    }
  }

  // keyboard on the time panels: arrows move / resize the interval
  for (const cv of [series.canvas, wavelet.canvas]) {
    cv.tabIndex = 0;
    cv.setAttribute('aria-label', 'Time series and wavelet. Left and right arrows move the interval, up and down change its length.');
    cv.addEventListener('keydown', (e) => {
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      let [c, n] = state.get('int');
      if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') c += (e.key === 'ArrowLeft' ? -1 : 1) * (e.shiftKey ? 7 : 1);
      else if (e.key === 'ArrowUp') n = Math.min(365, n + 2);
      else if (e.key === 'ArrowDown') n = Math.max(1, n - 2);
      else return;
      e.preventDefault();
      state.set({ int: [((c % 365) + 365) % 365, n] });
    });
  }
  // global keys: ? help, / search sessions (not while typing)
  document.addEventListener('keydown', (e) => {
    const t = e.target, typing = t && (t.isContentEditable || /^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName));
    if (typing || e.metaKey || e.ctrlKey || e.altKey || document.querySelector('dialog[open]')) return;
    if (e.key === '?') { e.preventDefault(); window.open('help.html', '_blank', 'noopener'); }
    if (e.key === '/') { e.preventDefault(); if ($('drawer').hidden) $('btn-sessions').click(); $('drawer-search').focus(); }
  });

  map.setState(state.all);
  series.setState(state.all);
  wavelet.setState(state.all);
  state.on((changed, st) => {
    map.setState(st);
    series.setState(st);
    wavelet.setState(st);
    const onsetKeys = state.get('disp') === 'onset' ? ['kind', 'band', 'sig', 'bg'] : [];
    if (changed.some((k) => ['ds', 'disp', 'int', 'nharm', ...onsetKeys].includes(k))) refreshMap();
    else if (lastMap && changed.some((k) => ['mapzoom', 'proj'].includes(k))) drawScalarMap();
    if (changed.some((k) => ['ds', 'box', 'nharm'].includes(k))) refreshBox();
  });
  refreshMap();
  refreshBox();
}

const fmt = (v) => (v === v && v != null ? String(+(+v).toPrecision(4)) : '–');

main().catch((e) => { status(String(e.message || e), true); console.error(e); });
