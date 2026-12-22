// Publication figures: redraw chosen panels off-screen at a journal size,
// stack them as (a), (b), (c), and save as SVG (vector lines and text, data
// as embedded images) or PNG at 300/600 dpi. Every file carries the view's
// link and an ACE session in its metadata (PNG tEXt / SVG <metadata>), and
// optionally prints the link under the figure. Dropping the file back on
// ACE reopens the exact view (see ui/sessions.js import).

import { SvgContext } from './svgctx.js';
import { pngWithMetadata } from './png.js';
import { toHash, intervalDays, dayLabel } from '../state.js';
import { displayById } from '../displays.js';

const BODY_PX = 11;                     // the views' body font size (CSS px)
const WIDTHS = [[8.5, '8.5 cm (one column)'], [12, '12 cm'], [17.5, '17.5 cm (two columns)']];
const SVG_DPR = 3;                      // resolution of data images embedded in SVG
const GAP = 4;                          // px between stacked panels

const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()));
const latS = (v) => `${Math.abs(v)}°${v < 0 ? 'S' : v > 0 ? 'N' : ''}`;
const lonS = (v) => { const w = ((v + 180) % 360 + 360) % 360 - 180; return `${Math.abs(+w.toFixed(2))}°${w < 0 ? 'W' : w > 0 ? 'E' : ''}`; };

// Draw one view into a given context at a given size, then put it back.
function renderPanel(view, ctx, w, h, dpr) {
  const keep = { canvas: view.canvas, ctx: view.ctx, w: view.w, h: view.h, dpr: view.dpr, image: view.image, drag: view.drag, note: view.note };
  try {
    Object.assign(view, { canvas: { width: Math.round(w * dpr), height: Math.round(h * dpr) }, ctx, w, h, dpr, drag: null });
    if ('image' in keep) view.image = null;
    if ('note' in keep) view.note = null;                // e.g. the wavelet's ✓ badge
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, w * dpr, h * dpr);
    view.redraw();
  } finally {
    Object.assign(view, keep);
    view.redraw();
  }
}

export function initFigures({ state, views, currentTab, currentSession, config, lib }) {
  const dlg = document.createElement('dialog');
  dlg.id = 'dlg-figure';
  dlg.innerHTML = `<form method="dialog" class="figform">
    <h3>Figure for publication</h3>
    <div class="figgrid">
      <div>
        <fieldset><legend>Panels, top to bottom (height in cm)</legend><div id="fig-panels"></div></fieldset>
        <label>Width <select id="fig-width">${WIDTHS.map(([v, t]) => `<option value="${v}"${v === 17.5 ? ' selected' : ''}>${t}</option>`).join('')}</select></label>
        <label>Text size <select id="fig-font">${[7, 8, 9, 10].map((p) => `<option${p === 8 ? ' selected' : ''}>${p}</option>`).join('')}</select> pt</label>
        <label>Format <select id="fig-format"><option value="svg">SVG (vector; opens in Illustrator, Inkscape)</option>
          <option value="png300">PNG, 300 dpi</option><option value="png600">PNG, 600 dpi</option></select></label>
        <label class="check"><input type="checkbox" id="fig-labels" checked>Panel labels (a), (b), …</label>
        <label class="check"><input type="checkbox" id="fig-link" checked>Print the link to this view under the figure</label>
        <p class="muted small">The file also carries the link and the view in its metadata: drop it on ACE to reopen it.</p>
      </div>
      <div class="figpreview"><img id="fig-preview" alt="figure preview"><div class="muted small" id="fig-size"></div></div>
    </div>
    <label>Suggested caption <textarea id="fig-caption" rows="4"></textarea></label>
    <div class="buttons"><button type="button" id="fig-copycap">Copy caption</button><button value="cancel">Close</button>
      <button type="button" class="primary" id="fig-save">Save figure</button></div>
  </form>`;
  document.body.appendChild(dlg);
  const $ = (id) => dlg.querySelector('#' + id);

  // ----- panels and their default heights (relative to the width)
  function panelList() {
    const st = state.all, t = currentTab();
    const out = [
      { id: 'map', label: 'Map', view: views.map, on: true },
      { id: 'series', label: 'Time series', view: views.series, on: true },
      { id: 'wavelet', label: 'Wavelet', view: views.wavelet, on: true },
    ];
    if (t?.view?.redraw) out.push({ id: 'tab', label: t.label, view: t.view, on: false });
    const L = 600, fw = L - 58;                                  // nominal layout width for the ratios
    const z = st.mapzoom && st.mapzoom.length === 4 ? st.mapzoom : [-90, 90, 0, 360];
    const fh = st.proj === 'll' ? fw * Math.abs(z[1] - z[0]) / Math.abs(z[3] - z[2]) : fw;
    const ratio = { map: (Math.min(fh, fw) + 24 + (views.map.data?.kind2d ? 72 : 58)) / L, series: 0.36, wavelet: 0.36, tab: st.tab === 'eof' ? 0.42 : 0.36 };
    for (const p of out) p.ratio = ratio[p.id];
    return out;
  }

  let panels = [];
  function fillPanels() {
    panels = panelList();
    const wcm = +$('fig-width').value;
    $('fig-panels').innerHTML = panels.map((p, i) => `<div class="figpanel"><label class="check"><input type="checkbox" data-i="${i}"${p.on ? ' checked' : ''}>${esc(p.label)}</label>
      <input type="number" step="0.1" min="1" max="30" data-h="${i}" value="${(p.ratio * wcm).toFixed(1)}"></div>`).join('');
  }

  function options() {
    const wcm = +$('fig-width').value, pt = +$('fig-font').value;
    const L = Math.round(wcm / 2.54 * 72 * BODY_PX / pt);   // layout px so that BODY_PX prints at `pt`
    const chosen = panels.map((p, i) => ({ ...p, on: $('fig-panels').querySelector(`[data-i="${i}"]`).checked,
      hcm: +$('fig-panels').querySelector(`[data-h="${i}"]`).value })).filter((p) => p.on && p.hcm > 0);
    for (const p of chosen) p.h = Math.round(p.hcm / wcm * L);
    return { wcm, pt, L, panels: chosen, labels: $('fig-labels').checked, link: $('fig-link').checked, format: $('fig-format').value };
  }

  // ----- the link, session and caption
  function link() {
    const base = config.publicUrl || (location.origin + location.pathname);
    return base.replace(/#.*$/, '') + toHash(state.all);
  }
  function caption(o) {
    const st = state.all, d = displayById(st.disp), days = intervalDays(st.int);
    const span = `${dayLabel(days[0])}–${dayLabel(days[days.length - 1])}`;
    const box = st.box ? `${latS(st.box[0])}–${latS(st.box[1])}, ${lonS(st.box[2])}–${lonS(st.box[3])}` : 'the box';
    const ds = lib.byName.get(st.ds), units = ds?.units ? ` (${ds.units})` : '';
    const fit = st.nharm === 1 ? 'annual harmonic' : 'annual and semiannual harmonics';
    const parts = { map: `map of ${d?.label?.toLowerCase() || st.disp} for ${span}${d?.kind2d ? `, events of type “${st.kind}” at periods ${st.band[0]}–${st.band[1]} d with I_sig ≥ ${st.sig}` : ''}`,
      series: `daily climatology averaged over ${box}${units} (black), its fit by the mean plus ${fit} (blue dashed) and the mean plus the HF component (orange); shading marks ${span}`,
      wavelet: `Paul wavelet amplitude of the HF component of that series; symbols mark events with I_sig ≥ ${st.sig} (◆ crest/dip, ■ rise/fall)`,
      tab: `${currentTab()?.label || 'lower panel'} for the box` };
    const L = 'abcdefgh';
    const body = o.panels.map((p, i) => `${o.labels && o.panels.length > 1 ? `(${L[i]}) ` : ''}${parts[p.id]}`).join('; ');
    return `${st.ds}: ${body}. Made with ACE, the Annual Cycle Explorer; this view: ${link()}`;
  }
  function sessionDoc(cap) {
    const cur = currentSession();
    const { s, ...st } = state.all;
    return JSON.stringify({ format: 'ace-session/1', sessions: [{ id: uuid(), title: cur?.title ? `${cur.title} (figure)` : `Figure: ${st.ds}`,
      notes: cap, created: new Date().toISOString().replace(/\.\d+Z$/, 'Z'), state: st }] });
  }

  // ----- link footer lines
  function footerLines(ctx, text, maxW) {
    const lines = []; let cur = '';
    for (const ch of text) { if (ctx.measureText(cur + ch).width > maxW && cur) { lines.push(cur); cur = ''; } cur += ch; }
    if (cur) lines.push(cur);
    return lines;
  }
  const FOOT_FONT = '8px system-ui, sans-serif', FOOT_LH = 10;

  // ----- raster
  async function renderPNG(o, dpi, forPreview = false) {
    const dpr = dpi ? (o.wcm / 2.54 * dpi) / o.L : (forPreview ? 1.5 : 2);
    const measure = document.createElement('canvas').getContext('2d'); measure.font = FOOT_FONT;
    const foot = o.link ? footerLines(measure, link(), o.L - 8) : [];
    const H = o.panels.reduce((a, p) => a + p.h + GAP, 0) + (foot.length ? foot.length * FOOT_LH + 4 : 0);
    const big = document.createElement('canvas');
    big.width = Math.round(o.L * dpr); big.height = Math.round(H * dpr);
    const g = big.getContext('2d');
    g.fillStyle = '#fff'; g.fillRect(0, 0, big.width, big.height);
    let y = 0;
    o.panels.forEach((p, i) => {
      const c = document.createElement('canvas');
      c.width = Math.round(o.L * dpr); c.height = Math.round(p.h * dpr);
      renderPanel(p.view, c.getContext('2d'), o.L, p.h, dpr);
      g.drawImage(c, 0, Math.round(y * dpr));
      if (o.labels && o.panels.length > 1) {
        g.setTransform(dpr, 0, 0, dpr, 0, 0);
        g.fillStyle = '#000'; g.font = 'bold 12px system-ui, sans-serif'; g.textAlign = 'left'; g.textBaseline = 'top';
        g.fillText(`(${'abcdefgh'[i]})`, 3, y + 3);
        g.setTransform(1, 0, 0, 1, 0, 0);
      }
      y += p.h + GAP;
    });
    if (foot.length) {
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      g.fillStyle = '#555'; g.font = FOOT_FONT; g.textAlign = 'left'; g.textBaseline = 'top';
      foot.forEach((l, k) => g.fillText(l, 4, y + 2 + k * FOOT_LH));
    }
    return { canvas: big, H };
  }

  // ----- vector
  function renderSVG(o, cap) {
    const measure = document.createElement('canvas').getContext('2d'); measure.font = FOOT_FONT;
    const url = link(), foot = o.link ? footerLines(measure, url, o.L - 8) : [];
    const H = o.panels.reduce((a, p) => a + p.h + GAP, 0) + (foot.length ? foot.length * FOOT_LH + 4 : 0);
    const out = [];
    let y = 0;
    o.panels.forEach((p, i) => {
      const ctx = new SvgContext(o.L * SVG_DPR, p.h * SVG_DPR);
      ctx.idPrefix = `p${i}`;
      renderPanel(p.view, ctx, o.L, p.h, SVG_DPR);
      const body = ctx.toSVG().replace(/id="clip(\d+)"/g, `id="p${i}clip$1"`).replace(/url\(#clip(\d+)\)/g, `url(#p${i}clip$1)`);
      out.push(`<g transform="translate(0 ${y}) scale(${1 / SVG_DPR})">\n${body}\n</g>`);
      if (o.labels && o.panels.length > 1) {
        out.push(`<text x="3" y="${y + 3 + 0.8 * 12}" font-family="Helvetica, Arial, sans-serif" font-size="12" font-weight="bold">(${'abcdefgh'[i]})</text>`);
      }
      y += p.h + GAP;
    });
    if (foot.length) {
      out.push(`<a href="${esc(url)}">` + foot.map((l, k) => `<text x="4" y="${y + 2 + 0.8 * 8 + k * FOOT_LH}" font-family="Helvetica, Arial, sans-serif" font-size="8" fill="#555">${esc(l)}</text>`).join('') + '</a>');
    }
    const hcm = H / o.L * o.wcm;
    return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${o.wcm}cm" height="${hcm.toFixed(2)}cm" viewBox="0 0 ${o.L} ${H}">
<title>${esc(`ACE figure: ${state.get('ds')}`)}</title>
<desc>${esc(cap)}</desc>
<metadata id="ace-session">${esc(sessionDoc(cap))}</metadata>
<rect width="${o.L}" height="${H}" fill="#fff"/>
${out.join('\n')}
</svg>`;
  }

  // ----- preview, save
  let pending = 0;
  async function preview() {
    const my = ++pending;
    await new Promise((r) => setTimeout(r, 120));
    if (my !== pending) return;
    const o = options();
    if (!o.panels.length) { $('fig-preview').removeAttribute('src'); $('fig-size').textContent = 'No panels chosen.'; return; }
    const { canvas, H } = await renderPNG(o, 0, true);
    $('fig-preview').src = canvas.toDataURL('image/png');
    $('fig-size').textContent = `${o.wcm} × ${(H / o.L * o.wcm).toFixed(1)} cm · text ${o.pt} pt`;
    $('fig-caption').value = caption(o);
  }
  function download(blob, name) {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob); a.download = name;
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(a.href), 5000);
  }
  async function save() {
    const o = options();
    if (!o.panels.length) return;
    const cap = $('fig-caption').value || caption(o);
    const name = `ACE_${state.get('ds')}_${o.panels.map((p) => p.id).join('-')}`.replace(/[^\w.-]+/g, '_');
    if (o.format === 'svg') return download(new Blob([renderSVG(o, cap)], { type: 'image/svg+xml' }), name + '.svg');
    const dpi = o.format === 'png600' ? 600 : 300;
    const { canvas } = await renderPNG(o, dpi);
    const blob = await new Promise((r) => canvas.toBlob(r, 'image/png'));
    download(await pngWithMetadata(blob, { Title: `ACE figure: ${state.get('ds')}`, Source: link(), Description: cap,
      Software: 'ACE, the Annual Cycle Explorer', 'ace-session': sessionDoc(cap) }, dpi), name + '.png');
  }

  dlg.addEventListener('change', (e) => { if (e.target.id === 'fig-width') fillPanels(); if (e.target.id !== 'fig-caption') preview(); });
  dlg.addEventListener('input', (e) => { if (e.target.dataset.h !== undefined) preview(); });
  $('fig-save').addEventListener('click', save);
  $('fig-copycap').addEventListener('click', () => navigator.clipboard?.writeText($('fig-caption').value));

  return {
    open() { fillPanels(); dlg.showModal(); preview(); },
    renderSVG: (o) => renderSVG({ ...options(), ...o }, ''),     // for tests
  };
}
