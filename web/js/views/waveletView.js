// Wavelet panel: |W| of the deviations over (day, period), long periods at the
// top, significant peaks marked by event type. Shares the series' time axis.
import { timeAxis, drawMonthAxis, bindTimeInteraction, TM } from './timeaxis.js';
import { fitText } from './text.js';
import { MAPS, robustRange } from './colormaps.js';
import { NDAYS, dayLabel } from '../state.js';

const TOP = 22, BOTTOM = 22;
// event types (ACE names): real part > 0 crest, < 0 dip; imaginary part < 0 rise, > 0 fall
export const EVENTS = {
  crest: { kind: 0, sign: 1, color: '#c00000', shape: 'diamond', label: 'crest' },
  dip: { kind: 0, sign: -1, color: '#1f4fd0', shape: 'diamond', label: 'dip' },
  rise: { kind: 1, sign: -1, color: '#0a8a3a', shape: 'square', label: 'rise' },
  fall: { kind: 1, sign: 1, color: '#d07000', shape: 'square', label: 'fall' },
};
export function eventOf(p) {
  if (p.kind === 0) return p.amp > 0 ? 'crest' : 'dip';
  return p.amp < 0 ? 'rise' : 'fall';
}

export class WaveletView {
  constructor(container, { onInterval, onZoom, onHover }) {
    this.el = container;
    container.innerHTML = '';
    this.canvas = document.createElement('canvas');
    this.canvas.style.cursor = 'col-resize';
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.data = null; this.st = null; this.drag = null; this.note = '';
    new ResizeObserver(() => this.resize()).observe(container);
    bindTimeInteraction(this.canvas, () => this.ax, {
      onInterval, onZoom,
      onDrag: (d) => { this.drag = d; this.redraw(); },
      onHover: (h) => onHover?.(h ? this.describe(h) : null),
    });
  }

  setState(st) { this.st = { ...st }; this.redraw(); }
  setData(d) {
    this.data = d;
    if (d && d.waveRe) {
      const n = NDAYS, ns = d.period.length;
      this.absW = new Float32Array(ns * n);
      for (let i = 0; i < ns * n; i++) this.absW[i] = Math.hypot(d.waveRe[i], d.waveIm[i]);
      this.vmax = robustRange(this.absW, 0, 0.995)[1];
    }
    this.redraw();
  }
  setNote(s) { this.note = s; this.redraw(); }

  resize() {
    const r = this.el.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    this.w = Math.max(100, r.width); this.h = Math.max(60, r.height); this.dpr = dpr;
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.redraw();
  }

  periodY(p) {
    const { period } = this.data;
    const lp0 = Math.log(period[0]), lp1 = Math.log(period[period.length - 1]);
    return TOP + (lp1 - Math.log(p)) / (lp1 - lp0) * (this.h - TOP - BOTTOM);
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx;
    c.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    c.clearRect(0, 0, this.w, this.h);
    const ax = this.ax = timeAxis(this.st, this.w);
    const y0 = TOP, y1 = this.h - BOTTOM;
    if (!this.data || !this.data.waveRe) return;
    const { period, peaks } = this.data;
    const ns = period.length, lut = MAPS.sequential;
    // image: one rect per (day, scale), drawn into an ImageData at device resolution
    const dpr = this.dpr, W = Math.round(ax.w * dpr), H = Math.round((y1 - y0) * dpr);
    const img = c.createImageData(W, H);
    const rowScale = new Int32Array(H);
    const lp0 = Math.log(period[0]), lp1 = Math.log(period[ns - 1]);
    for (let Y = 0; Y < H; Y++) {
      const lp = lp1 - (Y + 0.5) / H * (lp1 - lp0);
      rowScale[Y] = Math.max(0, Math.min(ns - 1, Math.round((lp - lp0) / (lp1 - lp0) * (ns - 1))));
    }
    for (let X = 0; X < W; X++) {
      const du = ax.toDay(ax.x0 + (X + 0.5) / dpr);
      const d = ((Math.round(du) % NDAYS) + NDAYS) % NDAYS;
      for (let Y = 0; Y < H; Y++) {
        const v = this.absW[rowScale[Y] * NDAYS + d] / this.vmax;
        const k = Math.max(0, Math.min(255, Math.round(v * 255)));
        const o = (Y * W + X) * 4;
        img.data[o] = lut[k * 3]; img.data[o + 1] = lut[k * 3 + 1]; img.data[o + 2] = lut[k * 3 + 2]; img.data[o + 3] = 255;
      }
    }
    c.save(); c.setTransform(1, 0, 0, 1, 0, 0);
    c.putImageData(img, Math.round(ax.x0 * dpr), Math.round(y0 * dpr));
    c.restore();
    c.setTransform(dpr, 0, 0, dpr, 0, 0);

    drawMonthAxis(c, ax, y0, y1, true, 'rgba(255,255,255,0.18)');
    c.save(); c.beginPath(); c.rect(ax.x0, y0, ax.w, y1 - y0); c.clip();
    // 10 and 180 day limits of the peak search
    c.strokeStyle = 'rgba(255,255,255,0.7)'; c.setLineDash([4, 4]); c.lineWidth = 1;
    for (const p of [10, 180]) { const y = this.periodY(p); c.beginPath(); c.moveTo(ax.x0, y); c.lineTo(ax.x0 + ax.w, y); c.stroke(); }
    c.setLineDash([]);
    // interval
    this.drawIntervalLines(c, ax, y0, y1);
    // peaks with sig >= st.sig
    const minsig = this.st.sig ?? 0.8;
    for (const p of peaks) {
      if (p.sig < minsig) continue;
      const ev = EVENTS[eventOf(p)];
      for (const du of ax.copies(p.day)) marker(c, ax.toX(du), this.periodY(p.period), ev, 4.5);
    }
    c.restore();
    c.strokeStyle = '#999'; c.lineWidth = 1; c.strokeRect(ax.x0, y0, ax.w, y1 - y0);
    // period axis
    c.fillStyle = '#444'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'right'; c.textBaseline = 'middle';
    for (const p of [8, 16, 32, 64, 128, 256]) {
      if (p < period[0] || p > period[ns - 1]) continue;
      c.fillText(String(p), ax.x0 - 4, this.periodY(p));
    }
    c.save(); c.translate(12, (y0 + y1) / 2); c.rotate(-Math.PI / 2); c.textAlign = 'center';
    c.fillText('period (days)', 0, 0); c.restore();
    // title, legend, note
    c.textAlign = 'left'; c.textBaseline = 'middle'; c.font = '600 12px system-ui, sans-serif'; c.fillStyle = '#222';
    let x = this.w - TM.right;
    c.font = '11px system-ui, sans-serif';
    const narrow = this.w < 620;
    for (const key of ['fall', 'rise', 'dip', 'crest']) {
      const ev = EVENTS[key], tw = narrow ? 0 : c.measureText(ev.label).width;
      x -= tw; c.fillStyle = '#333'; if (!narrow) c.fillText(ev.label, x, TOP / 2);
      x -= 10; marker(c, x, TOP / 2, ev, 4); x -= narrow ? 6 : 12;
    }
    c.font = '600 12px system-ui, sans-serif'; c.fillStyle = '#222';
    fitText(c, narrow ? `Wavelet |W| · I_sig ≥ ${minsig}` : `Wavelet |W| of HF · peaks with I_sig ≥ ${minsig}`, TM.left, TOP / 2, x - TM.left - 8);
    if (this.note) {
      c.font = '600 11px system-ui, sans-serif'; c.textAlign = 'left'; c.textBaseline = 'middle';
      const tw = c.measureText(this.note).width;
      c.fillStyle = 'rgba(255,255,255,0.88)';
      c.fillRect(ax.x0 + 3, y1 - 18, tw + 8, 15);
      c.fillStyle = this.note.startsWith('✓') ? '#0a7a2f' : '#b00020';
      c.fillText(this.note, ax.x0 + 7, y1 - 10);
    }
  }

  drawIntervalLines(c, ax, y0, y1) {
    const [centre, span] = this.st.int;
    const start = Math.round(centre - (span - 1) / 2);
    c.strokeStyle = 'rgba(255,255,255,0.9)'; c.lineWidth = 1.2;
    for (const du of ax.copies(((start % NDAYS) + NDAYS) % NDAYS)) {
      for (const x of [ax.toX(du - 0.5), ax.toX(du + span - 0.5)]) { c.beginPath(); c.moveTo(x, y0); c.lineTo(x, y1); c.stroke(); }
    }
    if (this.drag && this.drag.moved && !this.drag.zoom) {
      c.fillStyle = 'rgba(255,255,255,0.25)';
      const a = Math.min(this.drag.d0, this.drag.d1), b = Math.max(this.drag.d0, this.drag.d1);
      c.fillRect(ax.toX(a), y0, ax.toX(b) - ax.toX(a), y1 - y0);
    }
  }

  describe(h) {
    if (!this.data || !this.data.waveRe) return null;
    const d = ((Math.round(h.day) % NDAYS) + NDAYS) % NDAYS;
    const { period, peaks } = this.data, ns = period.length;
    const lp0 = Math.log(period[0]), lp1 = Math.log(period[ns - 1]);
    const lp = lp1 - (h.y - TOP) / (this.h - TOP - BOTTOM) * (lp1 - lp0);
    const j = Math.max(0, Math.min(ns - 1, Math.round((lp - lp0) / (lp1 - lp0) * (ns - 1))));
    let near = null, best = 12;
    for (const p of peaks) {
      if (p.sig < (this.st.sig ?? 0.8)) continue;
      for (const du of this.ax.copies(p.day)) {
        const dist = Math.hypot(this.ax.toX(du) - h.x, this.periodY(p.period) - h.y);
        if (dist < best) { best = dist; near = p; }
      }
    }
    return { day: d, period: period[j], absW: this.absW[j * NDAYS + d], peak: near, event: near ? eventOf(near) : null };
  }
}

function marker(c, x, y, ev, r) {
  c.beginPath();
  if (ev.shape === 'diamond') { c.moveTo(x, y - r * 1.25); c.lineTo(x + r, y); c.lineTo(x, y + r * 1.25); c.lineTo(x - r, y); c.closePath(); }
  else c.rect(x - r * 0.85, y - r * 0.85, r * 1.7, r * 1.7);
  c.fillStyle = ev.color; c.fill();
  c.strokeStyle = '#fff'; c.lineWidth = 1; c.stroke();
}
export { dayLabel };
