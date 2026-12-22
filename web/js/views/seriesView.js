// Time-series panel: box mean, harmonic fit and fit + deviations, with the
// interval shaded and the EOF window (feature plus wings) marked.
import { timeAxis, drawMonthAxis, bindTimeInteraction, TM } from './timeaxis.js';
import { fitText } from './text.js';
import { niceTicks } from './colormaps.js';
import { NDAYS, intervalDays, dayLabel } from '../state.js';

const TOP = 24, BOTTOM = 22;

export class SeriesView {
  constructor(container, { onInterval, onZoom, onHover }) {
    this.el = container;
    container.innerHTML = '';
    this.canvas = document.createElement('canvas');
    this.canvas.style.cursor = 'col-resize';
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.data = null; this.st = null; this.drag = null; this.message = 'Drag a box on the map';
    new ResizeObserver(() => this.resize()).observe(container);
    bindTimeInteraction(this.canvas, () => this.ax, {
      onInterval, onZoom,
      onDrag: (d) => { this.drag = d; this.redraw(); },
      onHover: (h) => {
        if (!h || !this.data) return onHover?.(null);
        const d = ((Math.round(h.day) % NDAYS) + NDAYS) % NDAYS;
        onHover?.({ day: d, value: this.data.series[d], fit: this.data.fit[d], units: this.data.units });
      },
    });
  }

  setState(st) { this.st = { ...st }; this.redraw(); }
  setData(d) { this.data = d; this.message = null; this.redraw(); }
  setMessage(m) { this.message = m; this.redraw(); }

  resize() {
    const r = this.el.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    this.w = Math.max(100, r.width); this.h = Math.max(60, r.height); this.dpr = dpr;
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.redraw();
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx;
    c.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    c.clearRect(0, 0, this.w, this.h);
    const ax = this.ax = timeAxis(this.st, this.w);
    const y0 = TOP, y1 = this.h - BOTTOM;
    if (!this.data) {
      c.fillStyle = '#888'; c.font = 'italic 13px system-ui, sans-serif'; c.textAlign = 'center';
      c.fillText(this.message || '', this.w / 2, this.h / 2);
      return;
    }
    const { series, fit, resid, coeffs, title, units } = this.data;
    const hf = Float64Array.from(resid, (v) => v + coeffs[0]);       // deviations about the mean (IDL "HF")
    let lo = Infinity, hi = -Infinity;
    for (const arr of [series, fit, hf]) for (const v of arr) if (v === v) { lo = Math.min(lo, v); hi = Math.max(hi, v); }
    const pad = (hi - lo) * 0.06 || 1; lo -= pad; hi += pad;
    const Y = (v) => y1 - (v - lo) / (hi - lo) * (y1 - y0);

    drawMonthAxis(c, ax, y0, y1);
    c.save(); c.beginPath(); c.rect(ax.x0, y0, ax.w, y1 - y0); c.clip();
    this.drawInterval(c, ax, y0, y1);
    const curve = (arr, color, width, dash) => {
      c.strokeStyle = color; c.lineWidth = width; c.setLineDash(dash || []);
      c.beginPath();
      let started = false;
      for (let du = Math.floor(ax.z0) - 1; du <= Math.ceil(ax.z1) + 1; du++) {
        const v = arr[((du % NDAYS) + NDAYS) % NDAYS];
        const x = ax.toX(du), y = Y(v);
        if (!(v === v)) { started = false; continue; }
        started ? c.lineTo(x, y) : c.moveTo(x, y); started = true;
      }
      c.stroke(); c.setLineDash([]);
    };
    curve(hf, '#e07b00', 1.1);
    curve(fit, '#1f5fa8', 1.6, [6, 3]);
    curve(series, '#111', 2);
    c.restore();

    c.strokeStyle = '#999'; c.lineWidth = 1; c.strokeRect(ax.x0, y0, ax.w, y1 - y0);
    c.fillStyle = '#444'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'right'; c.textBaseline = 'middle';
    for (const t of niceTicks(lo, hi, 5)) c.fillText(String(+t.toPrecision(4)), ax.x0 - 4, Y(t));
    c.save(); c.translate(12, (y0 + y1) / 2); c.rotate(-Math.PI / 2); c.textAlign = 'center';
    c.fillText(units || '', 0, 0); c.restore();
    // title + legend
    const narrow = this.w < 620;
    const legendLeft = this.legend(c, narrow ? [['#111', 'mean'], ['#1f5fa8', 'fit'], ['#e07b00', '+HF']]
      : [['#111', 'box mean'], ['#1f5fa8', `${this.data.nharm}-harmonic fit`], ['#e07b00', 'mean + HF']]);
    c.textAlign = 'left'; c.textBaseline = 'middle'; c.font = '600 12px system-ui, sans-serif'; c.fillStyle = '#222';
    fitText(c, title || '', TM.left, TOP / 2, legendLeft - TM.left - 12);
  }

  legend(c, items) {
    c.font = '11px system-ui, sans-serif'; c.textBaseline = 'middle';
    let x = this.w - TM.right;
    for (const [color, label] of items.reverse()) {
      const tw = c.measureText(label).width;
      x -= tw; c.fillStyle = '#333'; c.textAlign = 'left'; c.fillText(label, x, TOP / 2);
      x -= 18; c.strokeStyle = color; c.lineWidth = 2; c.beginPath(); c.moveTo(x, TOP / 2); c.lineTo(x + 14, TOP / 2); c.stroke();
      x -= 10;
    }
    return x;
  }

  drawInterval(c, ax, y0, y1) {
    const [centre, span] = this.st.int;
    const days = intervalDays(this.st.int);
    const start = days[0];
    for (const du of ax.copies(start)) {
      c.fillStyle = 'rgba(31,95,168,0.12)';
      c.fillRect(ax.toX(du - 0.5), y0, ax.toX(du + span - 0.5) - ax.toX(du - 0.5), y1 - y0);
      // EOF window: centre +/- 1.5 span (feature and its wings)
      c.strokeStyle = 'rgba(31,95,168,0.7)'; c.setLineDash([2, 3]); c.lineWidth = 1;
      const cu = du + (span - 1) / 2;
      for (const x of [ax.toX(cu - 1.5 * span), ax.toX(cu + 1.5 * span)]) { c.beginPath(); c.moveTo(x, y0); c.lineTo(x, y1); c.stroke(); }
      c.setLineDash([]);
    }
    if (this.drag && this.drag.moved && !this.drag.zoom) {
      c.fillStyle = 'rgba(212,0,0,0.15)';
      const a = Math.min(this.drag.d0, this.drag.d1), b = Math.max(this.drag.d0, this.drag.d1);
      c.fillRect(ax.toX(Math.round(a) - 0.5), y0, ax.toX(Math.round(b) + 0.5) - ax.toX(Math.round(a) - 0.5), y1 - y0);
    }
    if (this.drag && this.drag.moved && this.drag.zoom) {
      c.strokeStyle = '#000'; c.setLineDash([5, 4]);
      c.strokeRect(ax.toX(this.drag.d0), y0, ax.toX(this.drag.d1) - ax.toX(this.drag.d0), y1 - y0);
      c.setLineDash([]);
    }
  }
}
export { dayLabel };
