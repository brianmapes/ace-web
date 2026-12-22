// EOF panel: the spatial pattern of the chosen mode over the box (left) and
// its principal component over the window, centre +/- 1.5 span (right).
import { MAPS, niceTicks } from './colormaps.js';
import { drawMonthAxis } from './timeaxis.js';
import { intervalDays, dayLabel, NDAYS } from '../state.js';
import { latLabel, lonLabel } from './mapView.js';

const PAD = { left: 50, right: 14, top: 22, bottom: 44 };

export class EofView {
  constructor(container, { onHover }) {
    this.el = container;
    this.canvas = document.createElement('canvas');
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.onHover = onHover;
    this.data = null; this.st = null; this.coast = null; this.message = '';
    this.ro = new ResizeObserver(() => this.resize()); this.ro.observe(container);
    this.canvas.addEventListener('pointermove', (e) => this.hover(e));
    this.canvas.addEventListener('pointerleave', () => onHover?.(null));
  }

  destroy() { this.ro.disconnect(); }
  setCoast(lines) { this.coast = lines; this.redraw(); }
  setState(st) { this.st = { ...st }; this.redraw(); }
  // data: {modes, keep, days, f, nby, nbx, latv, lonv, hlat, dlon, units, title}
  setData(d) { this.data = d; this.message = ''; this.redraw(); }
  setMessage(m) { this.data = null; this.message = m; this.redraw(); }

  resize() {
    const r = this.el.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    this.w = Math.max(200, r.width); this.h = Math.max(80, r.height); this.dpr = dpr;
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.redraw();
  }

  mode() { return this.data.modes[Math.min(this.data.modes.length, this.st.emode || 1) - 1]; }

  // block k -> [lat0, lat1, lon0, lon1] (edges)
  blockEdges(by, bx) {
    const { f, latv, lonv, hlat, dlon } = this.data;
    const r0 = by * f, r1 = Math.min(latv.length, r0 + f), q0 = bx * f, q1 = Math.min(lonv.length, q0 + f);
    let a = Infinity, b = -Infinity;
    for (let r = r0; r < r1; r++) { a = Math.min(a, latv[r] - hlat[r]); b = Math.max(b, latv[r] + hlat[r]); }
    return [a, b, lonv[q0] - dlon / 2, lonv[q1 - 1] + dlon / 2];
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx;
    c.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    c.clearRect(0, 0, this.w, this.h);
    if (!this.data) {
      c.fillStyle = '#888'; c.font = 'italic 13px system-ui, sans-serif'; c.textAlign = 'center';
      c.fillText(this.message || '', this.w / 2, this.h / 2);
      return;
    }
    const split = Math.round(this.w * 0.42);
    this.drawPattern(c, 0, split);
    this.drawPC(c, split, this.w);
  }

  drawPattern(c, xa, xb) {
    const { nby, nbx, latv, lonv, hlat, dlon, units } = this.data, m = this.mode();
    const la0 = Math.min(...latv.map((l, r) => l - hlat[r])), la1 = Math.max(...latv.map((l, r) => l + hlat[r]));
    const lo0 = lonv[0] - dlon / 2, lo1 = lonv[lonv.length - 1] + dlon / 2;
    const fw = xb - xa - PAD.left - 10, fh = this.h - PAD.top - PAD.bottom;
    const s = Math.min(fw / (lo1 - lo0), fh / (la1 - la0));
    const w = (lo1 - lo0) * s, h = (la1 - la0) * s;
    const x0 = xa + PAD.left + (fw - w) / 2, y0 = PAD.top + (fh - h) / 2;
    const X = (lon) => x0 + (lon - lo0) * s, Y = (lat) => y0 + (la1 - lat) * s;
    let amax = 0; for (const v of m.map) if (v === v) amax = Math.max(amax, Math.abs(v));
    amax = amax || 1;
    const lut = MAPS.diverging;
    c.fillStyle = '#d9d9d9'; c.fillRect(x0, y0, w, h);
    this.cells = [];
    for (let by = 0; by < nby; by++) for (let bx = 0; bx < nbx; bx++) {
      const k = by * nbx + bx, v = m.map[k], e = this.blockEdges(by, bx);
      const rect = [X(e[2]), Y(e[1]), X(e[3]) - X(e[2]), Y(e[0]) - Y(e[1])];
      this.cells.push({ rect, k, e });
      if (!(v === v)) continue;
      const q = Math.max(0, Math.min(255, Math.round((v / amax + 1) / 2 * 255)));
      c.fillStyle = `rgb(${lut[q * 3]},${lut[q * 3 + 1]},${lut[q * 3 + 2]})`;
      c.fillRect(rect[0], rect[1], rect[2] + 0.6, rect[3] + 0.6);
    }
    // coastlines, unwrapped about the box centre
    if (this.coast) {
      const lc = (lo0 + lo1) / 2;
      c.save(); c.beginPath(); c.rect(x0, y0, w, h); c.clip();
      c.strokeStyle = '#111'; c.lineWidth = 0.9; c.beginPath();
      for (const line of this.coast) {
        let prev = null;
        for (const [lon, lat] of line) {
          const L = lon + 360 * Math.round((lc - lon) / 360);
          if (prev === null || Math.abs(L - prev) > 180) c.moveTo(X(L), Y(lat)); else c.lineTo(X(L), Y(lat));
          prev = L;
        }
      }
      c.stroke(); c.restore();
    }
    c.strokeStyle = '#444'; c.lineWidth = 1; c.strokeRect(x0, y0, w, h);
    c.fillStyle = '#333'; c.font = '11px system-ui, sans-serif';
    c.textAlign = 'right'; c.textBaseline = 'middle';
    c.fillText(latLabel(+la1.toFixed(1)), x0 - 4, y0 + 5); c.fillText(latLabel(+la0.toFixed(1)), x0 - 4, y0 + h - 5);
    c.textAlign = 'center'; c.textBaseline = 'top';
    c.fillText(lonLabel(+lo0.toFixed(1)), x0, y0 + h + 3); c.fillText(lonLabel(+lo1.toFixed(1)), x0 + w, y0 + h + 3);
    // colour bar under the pattern
    const cbx = xa + PAD.left, cbw = xb - xa - PAD.left - 10, cby = this.h - 20, cbh = 7;
    for (let i = 0; i < cbw; i++) {
      const q = Math.round(i / (cbw - 1) * 255);
      c.fillStyle = `rgb(${lut[q * 3]},${lut[q * 3 + 1]},${lut[q * 3 + 2]})`; c.fillRect(cbx + i, cby, 1.5, cbh);
    }
    c.textBaseline = 'top'; c.textAlign = 'left'; c.fillStyle = '#333';
    c.fillText(`−${+amax.toPrecision(2)}`, cbx, cby + cbh + 1);
    c.textAlign = 'right'; c.fillText(`+${+amax.toPrecision(2)}`, cbx + cbw, cby + cbh + 1);
    c.textAlign = 'center'; c.fillText(`${units || ''} per σ of PC`, cbx + cbw / 2, cby + cbh + 1);
    c.font = '600 12px system-ui, sans-serif'; c.textAlign = 'left'; c.textBaseline = 'middle'; c.fillStyle = '#222';
    c.fillText(`EOF ${this.st.emode || 1} pattern · ${(m.frac * 100).toFixed(1)}% of variance`, xa + PAD.left, PAD.top / 2, xb - xa - PAD.left);
  }

  drawPC(c, xa, xb) {
    const { days } = this.data, m = this.mode(), nt = days.length;
    const x0 = xa + PAD.left, w = xb - x0 - PAD.right, y0 = PAD.top, y1 = this.h - PAD.bottom;
    const z0 = days[0] - 0.5, z1 = days[0] + nt - 0.5;
    const ax = { z0, z1, x0, w, toX: (du) => x0 + (du - z0) / (z1 - z0) * w };
    // interval shading (the middle third of the window)
    const ints = intervalDays(this.st.int), k0 = days.indexOf(ints[0]);
    if (k0 >= 0) {
      c.fillStyle = 'rgba(31,95,168,0.12)';
      c.fillRect(ax.toX(days[0] + k0 - 0.5), y0, ax.toX(days[0] + k0 + ints.length - 0.5) - ax.toX(days[0] + k0 - 0.5), y1 - y0);
    }
    drawMonthAxis(c, ax, y0, y1);
    let lo = Math.min(...m.pc), hi = Math.max(...m.pc);
    const pad = (hi - lo) * 0.08 || 1; lo -= pad; hi += pad;
    const Y = (v) => y1 - (v - lo) / (hi - lo) * (y1 - y0);
    c.strokeStyle = '#bbb'; c.lineWidth = 1; c.beginPath(); c.moveTo(x0, Y(0)); c.lineTo(x0 + w, Y(0)); c.stroke();
    c.strokeStyle = '#111'; c.lineWidth = 1.8; c.beginPath();
    m.pc.forEach((v, t) => { const x = ax.toX(days[0] + t); t ? c.lineTo(x, Y(v)) : c.moveTo(x, Y(v)); });
    c.stroke();
    c.strokeStyle = '#999'; c.strokeRect(x0, y0, w, y1 - y0);
    c.fillStyle = '#444'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'right'; c.textBaseline = 'middle';
    for (const t of niceTicks(lo, hi, 5)) c.fillText(String(+t.toPrecision(3)), x0 - 4, Y(t));
    c.font = '600 12px system-ui, sans-serif'; c.textAlign = 'left'; c.fillStyle = '#222';
    c.fillText(`PC ${this.st.emode || 1} (standardized), ${dayLabel(days[0])} – ${dayLabel(days[nt - 1])}`, x0, PAD.top / 2, w);
    this.pcAxis = { ax, x0, w, y0, y1 };
  }

  hover(e) {
    if (!this.data) return;
    const r = this.canvas.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
    const m = this.mode();
    for (const cell of this.cells || []) {
      const [cx, cy, cw, ch] = cell.rect;
      if (x >= cx && x <= cx + cw && y >= cy && y <= cy + ch) {
        const e2 = cell.e, v = m.map[cell.k];
        return this.onHover?.({ text: `block ${latLabel(+((e2[0] + e2[1]) / 2).toFixed(2))}, ${lonLabel(+((e2[2] + e2[3]) / 2).toFixed(2))}: ` +
          (v === v ? `${+v.toPrecision(3)} ${this.data.units || ''} per σ` : 'dropped (missing days)') });
      }
    }
    const p = this.pcAxis;
    if (p && x >= p.x0 && x <= p.x0 + p.w && y >= p.y0 && y <= p.y1) {
      const t = Math.round((x - p.x0) / p.w * this.data.days.length - 0.5);
      if (t >= 0 && t < this.data.days.length) {
        return this.onHover?.({ text: `${dayLabel(this.data.days[t])}: PC ${this.st.emode || 1} = ${m.pc[t].toFixed(2)} σ` });
      }
    }
    this.onHover?.(null);
  }
}
export { NDAYS };
