// Lower-tab registry and controller. Each tab: {id, label, toolbar(st) -> html,
// create(view, ctx) -> view object, keys: state keys that trigger a refresh,
// refresh(view, st, ctx)}. Only the visible tab is built and refreshed; a tab
// recomputes when shown.
import { HovView } from './views/hovView.js';
import { EofView } from './views/eofView.js';
import { InterannView } from './views/interannView.js';
import { fitHarmonics } from './analysis/core.js';
import { oneSampleT, runningMean } from './analysis/stats.js';
import { latLabel, lonLabel } from './views/mapView.js';
import { robustRange } from './views/colormaps.js';
import { deviations } from './analysis/eof.js';
import { dayLabel, NDAYS, intervalDays } from './state.js';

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
    id: 'interann', label: 'Interannual', keys: ['ds', 'box', 'nharm', 'int', 't0', 'ifield', 'ismooth', 'icomp', 'iyears'],
    toolbar: (st) => `<label>Field <select data-key="ifield">
        <option value="dev"${st.ifield === 'dev' ? ' selected' : ''}>HF (data − climatological fit)</option>
        <option value="total"${st.ifield === 'total' ? ' selected' : ''}>total</option></select></label>
      <label title="Centred running mean, for display only; the bars and statistics use daily values">Smooth
        <select data-key="ismooth" data-num>${[1, 3, 5, 7, 11, 15, 21, 31].map((w) => `<option value="${w}"${st.ismooth === w ? ' selected' : ''}>${w === 1 ? 'none (daily)' : `${w} days`}</option>`).join('')}</select></label>
      <label title="Per-year bars: the interval mean, or the interval minus the equal span just before or after it">Bars
        <select data-key="icomp"><option value="zero"${st.icomp === 'zero' ? ' selected' : ''}>interval</option>
        <option value="before"${st.icomp === 'before' ? ' selected' : ''}>interval − span before</option>
        <option value="after"${st.icomp === 'after' ? ' selected' : ''}>interval − span after</option></select></label>
      <label title="Years used for the statistics (others are drawn grey)">Years
        <input data-iy="0" type="number" size="4" style="width:4.5em" value="${st.iyears ? st.iyears[0] : ''}" placeholder="first">–<input data-iy="1" type="number" style="width:4.5em" value="${st.iyears ? st.iyears[1] : ''}" placeholder="last"></label>
      <span class="muted" data-info></span>`,
    create: (el, ctx) => new InterannView(el, {
      ...ctx.timeCallbacks,
      onHover: (h) => ctx.readout(!h ? '' : h.kind === 'bar'
        ? `${h.year}: ${fmt(h.value)}${h.inRange ? '' : ' (outside the years used for the statistics)'}`
        : `${dayLabel(h.day)} ${h.year}: ${fmt(h.value)}${h.units ? ` ${h.units}` : ''}`),
    }),
    async refresh(view, st, ctx) {
      const ds = await ctx.dataset();
      if (!ds.hasInterann) {
        const have = ctx.lib ? ctx.lib.names().filter((n) => ctx.lib.entry(n)?.interann) : [];
        return view.setMessage(`No interannual (multi-year) data for ${ds.name}. ` + (have.length
          ? `Datasets with it here: ${have.join(', ')}.` : 'None of the loaded sources has any; add it with aceprep interann and view it in Pro mode (aceprep serve).'));
      }
      const [ia, clim] = await Promise.all([ds.boxInterann(st.box), ds.boxSeries(st.box)]);
      const { years, rows } = ia, ny = years.length;
      const dev = st.ifield === 'dev';
      const fit = fitHarmonics(clim.series, st.nharm).fit;
      const vals = new Float64Array(rows.length);
      for (let k = 0; k < rows.length; k++) vals[k] = dev ? rows[k] - fit[k % NDAYS] : rows[k];
      const W = Math.max(1, Math.round(st.ismooth || 1)) | 1;
      const shown = runningMean(vals, W);
      // interval (and comparison span) in each row's frame: rows start on 1 Jan; an interval
      // before t0 belongs to the next year, so rows read like the axis (t0 .. t0+364)
      const span = st.int[1], s0 = intervalDays(st.int)[0], t0 = st.t0 || 0;
      const su = s0 + NDAYS * Math.ceil((t0 - 0.5 - s0) / NDAYS);
      const mean = (r, a) => { let n = 0, m = 0; for (let d = a; d < a + span; d++) { const k = r * NDAYS + d; const v = k >= 0 && k < vals.length ? vals[k] : NaN; if (v === v) { m += v; n++; } } return n >= span / 2 ? m / n : NaN; };
      const off = st.icomp === 'before' ? -span : st.icomp === 'after' ? span : null;
      const bars = Float64Array.from({ length: ny }, (_, r) => (off == null ? mean(r, su) : mean(r, su) - mean(r, su + off)));
      const [ya, yb] = st.iyears && st.iyears.length === 2 ? st.iyears : [years[0], years[ny - 1]];
      const barYears = Array.from(years, (y) => y + Math.floor(su / NDAYS));   // the year each bar's interval starts in
      const inRange = barYears.map((y) => y >= ya && y <= yb);
      const T = oneSampleT([...bars].filter((_, r) => inRange[r]));
      const p = (x) => (x === x ? (x < 0.001 ? '< 0.001' : `= ${x.toFixed(x < 0.1 ? 3 : 2)}`) : '–');
      const testable = dev || off != null;
      const f3 = (x) => (x === x ? String(+x.toPrecision(3)) : '–');
      const statsText = testable
        ? [`${ya}–${yb}: mean ${f3(T.mean)} ${ds.units || ''}`, `${T.npos}/${T.n} > 0 · t ${T.t === T.t ? T.t.toFixed(2) : '–'}, p ${p(T.p)}`]
        : [`${ya}–${yb}: mean ${f3(T.mean)} ${ds.units || ''}`, `s.d. across years ${f3(T.sd)}`];
      const ivl = `${dayLabel(s0)}–${dayLabel(s0 + span - 1)}`;
      const barLabel = off == null ? `${ivl} mean` : `${ivl} − ${span} d ${off < 0 ? 'before' : 'after'}`;
      let vmin, vmax;
      if (dev) { const sorted = [...shown].filter((v) => v === v).map(Math.abs).sort((a, b) => a - b); const m = sorted.length ? sorted[Math.floor(0.98 * (sorted.length - 1))] : 1; vmin = -(m || 1); vmax = m || 1; }
      else [vmin, vmax] = robustRange(shown);
      const what = dev ? `HF (data − ${st.nharm}-harmonic fit)` : 'total';
      view.setData({
        years, barYears, shown, bars, inRange, barMean: T.mean, statsText, barLabel,
        cmap: dev ? 'diverging' : 'sequential', vmin, vmax, units: ds.units,
        title: `${ds.name} ${what} by year${W > 1 ? `, ${W}-day running mean` : ', daily'}`,
      });
      const info = ctx.toolbarEl.querySelector('[data-info]');
      if (info) info.textContent = `${ia.ncells} cells · ${years[0]}–${years[ny - 1]} · bars: ${barLabel}, ${statsText.join(', ')}`
        + (testable ? ` (t-test across years, two-sided; sign test p ${p(T.pSign)})` : '');
    },
  },
];

const fmt = (v) => (v === v && v != null ? String(+(+v).toPrecision(4)) : '–');

// ctx: {dataset() -> Promise<Dataset>, runEOF(msg) -> Promise, coast: Promise<lines>, timeCallbacks}
export function initTabs(bar, body, state, ctx) {
  let tab = null, view = null, token = 0;
  body.innerHTML = '<div class="tabtools"></div><div class="tabview"></div><div class="tabreadout muted"></div>';
  const tools = body.querySelector('.tabtools'), viewEl = body.querySelector('.tabview'), ro = body.querySelector('.tabreadout');
  const c = { ...ctx, toolbarEl: tools, readout: (t) => { ro.textContent = t || ' '; } };

  tools.addEventListener('change', (e) => {
    const t = e.target, k = t.dataset?.key;
    if (k) return state.set({ [k]: 'num' in t.dataset ? Number(t.value) : t.value });
    if (t.dataset?.iy != null) {                     // Interannual "Years" pair
      const ins = tools.querySelectorAll('[data-iy]'), a = Number(ins[0].value), b = Number(ins[1].value);
      state.set({ iyears: ins[0].value && ins[1].value && a <= b ? [a, b] : null });
    }
  });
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
