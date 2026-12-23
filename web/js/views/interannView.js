// Interannual panel: a year x day image of box-mean values (top row = first year)
// on the shared periodic time axis, and beside it one bar per year: the
// interval mean (or the interval minus the span before it). Dragging sets the
// interval and shift-drag or the wheel zooms time, as in the other panels.
import { timeAxis, drawMonthAxis, bindTimeInteraction } from './timeaxis.js';
import { fitText } from './text.js';
import { MAPS, niceTicks } from './colormaps.js';
import { NDAYS, intervalDays } from '../state.js';

const MG = { left: 50, right: 62 }, TOP = 46, BOTTOM = 22, BARS = 190, BARGAP = 18;
const IN = '#1f5fa8', OUT = '#bdbdbd';

export class InterannView {
  constructor(container, { onInterval, onZoom, onHover }) {
    this.el = container;
    this.canvas = document.createElement('canvas');
    this.canvas.style.cursor = 'col-resize';
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.data = null; this.st = null; this.drag = null; this.message = '';
    this.ro = new ResizeObserver(() => this.resize()); this.ro.observe(container);
    bindTimeInteraction(this.canvas, () => this.ax, {
      onInterval, onZoom,
      onDrag: (d) => { this.drag = d; this.redraw(); },
      onHover: (h) => {
        if (!h || !this.data || !this.rowAt) return onHover?.(this.barHover(h));
        const r = this.rowAt(h.y);
        if (r < 0) return onHover?.(null);
        const u = Math.round(h.day), k = r * NDAYS + u;
        const { shown, years } = this.data;
        onHover?.({ kind: 'cell', year: years[r] + Math.floor(u / NDAYS), day: u, value: k >= 0 && k < shown.length ? shown[k] : NaN, units: this.data.units });
      },
    });
    this.canvas.addEventListener('pointermove', (e) => {
      if (!this.data || !this.barBox) return;
      const r = this.canvas.getBoundingClientRect(), x = e.clientX - r.left, y = e.clientY - r.top;
      if (x >= this.barBox.x0 && x <= this.barBox.x1) onHover?.(this.barHover({ x, y }));
    });
  }

  barHover(h) {
    if (!h || !this.data || !this.barBox || !this.rowAt) return null;
    if (h.x < this.barBox.x0 || h.x > this.barBox.x1) return null;
    const r = this.rowAt(h.y);
    return r < 0 ? null : { kind: 'bar', year: (this.data.barYears || this.data.years)[r], value: this.data.bars[r], inRange: this.data.inRange[r] };
  }

  destroy() { this.ro.disconnect(); }
  setState(st) { this.st = { ...st }; this.redraw(); }
  // data: {years, shown (ny*365, continuous, displayed), bars (ny), inRange (ny bool), stats,
  //        cmap, vmin, vmax, units, title, barLabel, statsText, rowFrom (day the rows start, for labels)}
  setData(d) { this.data = d; this.message = ''; this.redraw(); }
  setMessage(m) { this.data = null; this.message = m; this.redraw(); }

  resize() {
    const r = this.el.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    this.w = Math.max(160, r.width); this.h = Math.max(80, r.height); this.dpr = dpr;
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.redraw();
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx, dpr = this.dpr;
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    c.clearRect(0, 0, this.w, this.h);
    const barsW = this.w > 400 ? Math.round(Math.min(BARS, 0.26 * this.w)) : 0;
    const ax = this.ax = timeAxis(this.st, this.w - barsW - (barsW ? BARGAP : 0), MG);
    const y0 = TOP, y1 = this.h - BOTTOM;
    if (!this.data) {
      this.rowAt = null; this.barBox = null;
      c.fillStyle = '#888'; c.font = 'italic 13px system-ui, sans-serif'; c.textAlign = 'center';
      wrapText(c, this.message || '', this.w / 2, this.h / 2, this.w - 40, 17);
      return;
    }
    const { years, shown, cmap, vmin, vmax, units, title } = this.data;
    const ny = years.length, rh = (y1 - y0) / ny;
    this.rowAt = (y) => (y < y0 || y > y1 ? -1 : Math.min(ny - 1, Math.floor((y - y0) / rh)));

    // image: row r, unwrapped day u -> continuous index r*365 + u (u may run into the next year)
    const X0 = Math.round(ax.x0 * dpr), X1 = Math.round((ax.x0 + ax.w) * dpr);
    const Y0 = Math.round(y0 * dpr), Y1 = Math.round(y1 * dpr);
    const img = c.createImageData(X1 - X0, Y1 - Y0), px = img.data;
    const lut = MAPS[cmap] || MAPS.sequential, span = vmax - vmin || 1;
    const dayOf = new Int32Array(X1 - X0);
    for (let X = X0; X < X1; X++) dayOf[X - X0] = Math.round(ax.toDay((X + 0.5) / dpr));
    for (let Y = Y0; Y < Y1; Y++) {
      const r = this.rowAt((Y + 0.5) / dpr);
      if (r < 0) continue;
      for (let X = X0; X < X1; X++) {
        const k = r * NDAYS + dayOf[X - X0], o = ((Y - Y0) * (X1 - X0) + (X - X0)) * 4;
        const v = k >= 0 && k < shown.length ? shown[k] : NaN;
        if (!(v === v)) { px[o] = px[o + 1] = px[o + 2] = 230; px[o + 3] = 255; continue; }
        let q = Math.round((v - vmin) / span * 255); q = q < 0 ? 0 : q > 255 ? 255 : q;
        px[o] = lut[q * 3]; px[o + 1] = lut[q * 3 + 1]; px[o + 2] = lut[q * 3 + 2]; px[o + 3] = 255;
      }
    }
    c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.putImageData(img, X0, Y0); c.restore();
    drawMonthAxis(c, ax, y0, y1, true, 'rgba(0,0,0,0.12)');
    this.drawInterval(c, ax, y0, y1);
    c.strokeStyle = '#666'; c.lineWidth = 1; c.strokeRect(ax.x0, y0, ax.w, y1 - y0);

    // year labels (rows that cross 31 Dec are labelled like 2003–04)
    c.fillStyle = '#333'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'right'; c.textBaseline = 'middle';
    const step = Math.max(1, Math.ceil(14 / rh));
    const k0 = Math.floor(ax.z0 / NDAYS), cross = Math.floor((ax.z1 - 1e-6) / NDAYS) > k0;
    for (let r = 0; r < ny; r++) {
      if ((years[r] - years[0]) % step) continue;
      const y = years[r] + k0;
      c.fillText(cross ? `${y}–${String((y + 1) % 100).padStart(2, '0')}` : String(y), ax.x0 - 5, y0 + (r + 0.5) * rh);
    }

    // colour bar (vertical, between image and bars)
    const bx = ax.x0 + ax.w + 10, bw = 10;
    for (let i = 0; i < Math.ceil(y1 - y0); i++) {
      const q = Math.round((1 - i / (y1 - y0 - 1)) * 255);
      c.fillStyle = `rgb(${lut[q * 3]},${lut[q * 3 + 1]},${lut[q * 3 + 2]})`;
      c.fillRect(bx, y0 + i, bw, 1.5);
    }
    c.strokeStyle = '#444'; c.lineWidth = 0.8; c.strokeRect(bx, y0, bw, y1 - y0);
    c.fillStyle = '#333'; c.textAlign = 'left';
    for (const t of niceTicks(vmin, vmax, 5)) c.fillText(String(+t.toPrecision(3)), bx + bw + 3, y1 - (t - vmin) / span * (y1 - y0));
    c.textBaseline = 'bottom'; c.fillText(units || '', bx - 2, y0 - 2);

    c.font = '600 12px system-ui, sans-serif'; c.textBaseline = 'middle'; c.fillStyle = '#222'; c.textAlign = 'left';
    fitText(c, title || '', ax.x0, 10, this.w - ax.x0 - 8);          // full width: the bars' text sits below
    if (barsW) this.drawBars(c, this.w - barsW, this.w - 8, y0, y1, rh);
    else this.barBox = null;
  }

  drawBars(c, x0, x1, y0, y1, rh) {
    const { bars, inRange, barLabel, statsText, barMean } = this.data;
    this.barBox = { x0, x1 };
    let m = 0;
    for (const v of bars) if (v === v) m = Math.max(m, Math.abs(v));
    m = m || 1;
    const allPos = bars.every((v) => !(v < 0));
    const lo = allPos ? 0 : -m, hi = m, X = (v) => x0 + (v - lo) / (hi - lo) * (x1 - x0);
    c.fillStyle = '#fafafa'; c.fillRect(x0, y0, x1 - x0, y1 - y0);
    for (let r = 0; r < bars.length; r++) {
      const v = bars[r];
      if (!(v === v)) continue;
      c.fillStyle = inRange[r] ? IN : OUT;
      const a = X(Math.min(0, v)), b = X(Math.max(0, v));
      c.fillRect(a, y0 + r * rh + rh * 0.12, Math.max(1, b - a), Math.max(1, rh * 0.76));
    }
    c.strokeStyle = '#222'; c.lineWidth = 1;
    c.beginPath(); c.moveTo(X(0), y0); c.lineTo(X(0), y1); c.stroke();
    if (barMean === barMean) {
      c.strokeStyle = IN; c.setLineDash([4, 3]);
      c.beginPath(); c.moveTo(X(barMean), y0); c.lineTo(X(barMean), y1); c.stroke(); c.setLineDash([]);
    }
    c.strokeStyle = '#666'; c.strokeRect(x0, y0, x1 - x0, y1 - y0);
    c.fillStyle = '#333'; c.font = '10px system-ui, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'top';
    for (const t of niceTicks(lo, hi, 4)) if (t >= lo && t <= hi) c.fillText(String(+t.toPrecision(3)), X(t), y1 + 3);
    // bars' heading and statistics: right-aligned over the bars, free to extend left over the colour bar
    const [l1, l2] = Array.isArray(statsText) ? statsText : [statsText || '', ''];
    const room = Math.min(x1 - 4, (x1 - x0) * 1.9);
    c.textBaseline = 'middle'; c.fillStyle = '#222'; c.font = '600 10.5px system-ui, sans-serif';
    const head = barLabel || '';
    let w = c.measureText(head).width; c.font = '10.5px system-ui, sans-serif';
    const tail = l1 ? `: ${l1}` : '';
    const wt = c.measureText(tail).width, total = Math.min(room, w + wt);
    c.textAlign = 'left'; c.font = '600 10.5px system-ui, sans-serif';
    w = fitText(c, head, x1 - total, 24, Math.min(w, total));             // the heading first; the numbers take what is left
    c.font = '10.5px system-ui, sans-serif'; c.fillStyle = '#333';
    fitText(c, tail, x1 - total + w, 24, total - w);
    c.textAlign = 'right';
    fitText(c, l2, x1, 37, room);
    c.textAlign = 'left';
  }

  drawInterval(c, ax, y0, y1) {
    const span = this.st.int[1], start = intervalDays(this.st.int)[0];
    const lines = (du, col, dash) => {
      c.strokeStyle = col; c.lineWidth = 1.5; c.setLineDash(dash);
      for (const x of [ax.toX(du - 0.5), ax.toX(du + span - 0.5)]) { c.beginPath(); c.moveTo(x, y0); c.lineTo(x, y1); c.stroke(); }
      c.setLineDash([]);
    };
    for (const du of ax.copies(start)) {
      lines(du, '#000', []);
      if (this.st.icomp === 'before') lines(du - span, '#000', [2, 3]);
      if (this.st.icomp === 'after') lines(du + span, '#000', [2, 3]);
    }
    if (this.drag && this.drag.moved) {
      const a = Math.min(this.drag.d0, this.drag.d1), b = Math.max(this.drag.d0, this.drag.d1);
      if (this.drag.zoom) { c.setLineDash([5, 4]); c.strokeStyle = '#000'; c.strokeRect(ax.toX(a), y0, ax.toX(b) - ax.toX(a), y1 - y0); c.setLineDash([]); }
      else { c.fillStyle = 'rgba(0,0,0,0.15)'; c.fillRect(ax.toX(Math.round(a) - 0.5), y0, ax.toX(Math.round(b) + 0.5) - ax.toX(Math.round(a) - 0.5), y1 - y0); }
    }
  }
}

function wrapText(c, text, x, y, maxW, lh) {
  const words = text.split(' '), lines = [];
  let cur = '';
  for (const w of words) {
    const t = cur ? `${cur} ${w}` : w;
    if (c.measureText(t).width > maxW && cur) { lines.push(cur); cur = w; } else cur = t;
  }
  if (cur) lines.push(cur);
  lines.forEach((l, i) => c.fillText(l, x, y + (i - (lines.length - 1) / 2) * lh));
}
