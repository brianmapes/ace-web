// Lower-tab registry and controller. Each tab: {id, label, toolbar(st) -> html,
// create(view, ctx) -> view object, keys: state keys that trigger a refresh,
// refresh(view, st, ctx)}. Only the visible tab is built and refreshed; a tab
// recomputes when shown. Interannual is a documented stub.
import { HovView } from './views/hovView.js';
import { EofView } from './views/eofView.js';
import { latLabel, lonLabel } from './views/mapView.js';
import { robustRange } from './views/colormaps.js';
import { deviations } from './analysis/eof.js';
import { dayLabel, NDAYS } from './state.js';

const fieldSelect = (key, val) => `<label>Field <select data-key="${key}">
  <option value="total"${val === 'total' ? ' selected' : ''}>total</option>
  <option value="dev"${val === 'dev' ? ' selected' : ''}>HF (data − harmonic fit)</option></select></label>`;

// Box block, optionally as deviations from the fit.
async function boxField(ds, st, which) {
  const b = await ds.boxBlock(st.box);
  if (which === 'dev') {
    const h = await ds.harmCells(b.lats, b.lons);
    b.field = deviations(b.block, h, b.lats.length, b.lons.length, st.nharm);
  } else b.field = b.block;
  return b;
}

function colourSpec(rows, which) {
  let [vmin, vmax] = robustRange(rows);
  if (which === 'dev') { const m = Math.max(Math.abs(vmin), Math.abs(vmax)) || 1; return { cmap: 'diverging', vmin: -m, vmax: m }; }
  return { cmap: 'sequential', vmin, vmax };
}

function hovTab(id, label, alongLat) {
  return {
    id, label, keys: ['ds', 'box', 'nharm', 'tfield'],
    toolbar: (st) => fieldSelect('tfield', st.tfield) +
      `<span class="muted">${alongLat ? 'mean over the box longitudes' : 'cos(lat)-weighted mean over the box latitudes'} · drag to set the interval, shift-drag or wheel to zoom time</span>`,
    create: (el, ctx) => new HovView(el, {
      ...ctx.timeCallbacks,
      yLabel: (v) => (alongLat ? latLabel(+v.toFixed(2)) : lonLabel(+v.toFixed(2))),
      onHover: (h) => ctx.readout(h ? `${dayLabel(h.day)}, ${alongLat ? latLabel(+h.y.toFixed(2)) : lonLabel(+h.y.toFixed(2))}: ${fmt(h.value)} ${h.units || ''}` : ''),
    }),
    async refresh(view, st, ctx) {
      const ds = await ctx.dataset();
      const b = await boxField(ds, st, st.tfield);
      const nla = b.lats.length, nlo = b.lons.length, ny = alongLat ? nla : nlo;
      const rows = new Float64Array(ny * NDAYS), F = b.field;
      const cl = b.latv.map((l) => Math.cos(l * Math.PI / 180));
      for (let y = 0; y < ny; y++) {
        for (let t = 0; t < NDAYS; t++) {
          let num = 0, den = 0;
          if (alongLat) for (let q = 0; q < nlo; q++) { const v = F[(y * nlo + q) * NDAYS + t]; if (v === v) { num += v; den += 1; } }
          else for (let r = 0; r < nla; r++) { const v = F[(r * nlo + y) * NDAYS + t]; if (v === v) { num += v * cl[r]; den += cl[r]; } }
          rows[y * NDAYS + t] = den ? num / den : NaN;
        }
      }
      const what = st.tfield === 'dev' ? `HF (data − ${st.nharm}-harmonic fit)` : 'total';
      view.setData({ rows, yv: alongLat ? b.latv : b.lonv, ...colourSpec(rows, st.tfield), units: ds.units,
        title: `${ds.name} ${what}: ${alongLat ? 'latitude' : 'longitude'} × day of year` });
    },
  };
}

export const TABS = [
  hovTab('lattime', 'Lat–time', true),
  hovTab('lontime', 'Lon–time', false),
  {
    id: 'eof', label: 'EOF', keys: ['ds', 'box', 'nharm', 'int', 'efield'],
    toolbar: (st) => fieldSelect('efield', st.efield) +
      ` <span class="seg">${[1, 2, 3].map((k) => `<button data-mode="${k}" aria-pressed="${st.emode === k}">EOF ${k}<span class="frac" data-frac="${k}"></span></button>`).join('')}</span>
      <span class="muted" data-info></span>`,
    create: (el, ctx) => {
      const v = new EofView(el, { onHover: (h) => ctx.readout(h ? h.text : '') });
      ctx.coast.then((c) => c && v.setCoast(c));
      return v;
    },
    async refresh(view, st, ctx) {
      const ds = await ctx.dataset();
      const b = await ds.boxBlock(st.box);
      const harm = st.efield === 'dev' ? await ds.harmCells(b.lats, b.lons) : null;
      const r = await ctx.runEOF({ block: b.block, harm, latv: b.latv, nla: b.lats.length, nlo: b.lons.length, nharm: st.nharm, int: st.int });
      if (r.error) return view.setMessage(`EOF: ${r.error}`);
      const kept = r.keep.reduce((a, v) => a + v, 0);
      const hlat = b.lats.map((j) => Math.abs(ds.halfLat(j)));
      view.setData({ ...r, latv: b.latv, lonv: b.lonv, hlat, dlon: ds.dlon, units: ds.units });
      ctx.toolbarEl.querySelectorAll('[data-frac]').forEach((s) => {
        const m = r.modes[+s.dataset.frac - 1]; s.textContent = m ? ` ${(m.frac * 100).toFixed(0)}%` : '';
      });
      const info = ctx.toolbarEl.querySelector('[data-info]');
      if (info) info.textContent = `${kept} ${r.f > 1 ? `blocks of ${r.f}×${r.f} cells` : 'cells'} × ${r.nt} days (interval ± its span) · ${st.efield === 'dev' ? `HF (data − ${st.nharm}-harmonic fit)` : 'total field'}, window mean removed, √cos(lat) weights`;
    },
  },
  {
    id: 'interann', label: 'Interannual', keys: [],
    toolbar: () => '',
    create: (el) => { el.innerHTML = `<div class="placeholder">Needs interannual (multi-year) data for this dataset, available in Pro mode.
      This tab will show the day-of-year × year matrix of box-mean anomalies from the harmonic fit.</div>`; return {}; },
  },
];

const fmt = (v) => (v === v && v != null ? String(+(+v).toPrecision(4)) : '–');

// ctx: {dataset() -> Promise<Dataset>, runEOF(msg) -> Promise, coast: Promise<lines>, timeCallbacks}
export function initTabs(bar, body, state, ctx) {
  let tab = null, view = null, token = 0;
  body.innerHTML = '<div class="tabtools"></div><div class="tabview"></div><div class="tabreadout muted"></div>';
  const tools = body.querySelector('.tabtools'), viewEl = body.querySelector('.tabview'), ro = body.querySelector('.tabreadout');
  const c = { ...ctx, toolbarEl: tools, readout: (t) => { ro.textContent = t || ' '; } };

  tools.addEventListener('change', (e) => { const k = e.target.dataset?.key; if (k) state.set({ [k]: e.target.value }); });
  tools.addEventListener('click', (e) => { const b = e.target.closest('[data-mode]'); if (b) state.set({ emode: +b.dataset.mode }); });

  const refresh = async () => {
    if (!tab?.refresh) return;
    const my = ++token;
    view.setMessage?.('computing…');
    try {
      const st = state.all;
      await tab.refresh({ setData: (d) => my === token && view.setData(d), setMessage: (m) => my === token && view.setMessage(m) }, st, c);
    } catch (e) {
      if (my === token) view.setMessage?.(String(e.message || e));
      console.error(e);
    }
  };

  const show = () => {
    const cur = state.get('tab');
    tab = TABS.find((t) => t.id === cur) || TABS[0];
    bar.innerHTML = '';
    for (const t of TABS) {
      const b = document.createElement('button');
      b.textContent = t.label; b.setAttribute('role', 'tab');
      b.setAttribute('aria-selected', String(t.id === tab.id));
      b.addEventListener('click', () => state.set({ tab: t.id }));
      bar.appendChild(b);
    }
    view?.destroy?.();
    viewEl.innerHTML = '';
    tools.innerHTML = tab.toolbar(state.all);
    c.readout('');
    view = tab.create(viewEl, c);
    view.setState?.(state.all);
    refresh();
  };

  state.on((changed, st) => {
    if (changed.includes('tab')) return show();
    view?.setState?.(st);
    if (changed.includes('emode')) tools.querySelectorAll('[data-mode]').forEach((b) => b.setAttribute('aria-pressed', String(+b.dataset.mode === st.emode)));
    if (changed.some((k) => (tab.keys || []).includes(k))) refresh();
  });
  show();
  return { current: () => (tab ? { id: tab.id, label: tab.label, view } : null) };
}
