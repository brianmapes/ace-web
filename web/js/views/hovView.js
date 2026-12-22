// Lat-time and lon-time panels: a (y x day) image on the shared periodic time
// axis, with the interval marked. Dragging sets the interval and shift-drag or
// the wheel zooms time, as in the series panel.
import { timeAxis, drawMonthAxis, bindTimeInteraction } from './timeaxis.js';
import { fitText } from './text.js';
import { MAPS, niceTicks, degreeTicks } from './colormaps.js';
import { NDAYS, intervalDays } from '../state.js';

const MG = { left: 58, right: 86 }, TOP = 22, BOTTOM = 22;

export class HovView {
  // yLabel: (value) => axis label text
  constructor(container, { onInterval, onZoom, onHover, yLabel }) {
    this.el = container;
    this.canvas = document.createElement('canvas');
    this.canvas.style.cursor = 'col-resize';
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.yLabel = yLabel;
    this.data = null; this.st = null; this.drag = null; this.message = '';
    this.ro = new ResizeObserver(() => this.resize()); this.ro.observe(container);
    bindTimeInteraction(this.canvas, () => this.ax, {
      onInterval, onZoom,
      onDrag: (d) => { this.drag = d; this.redraw(); },
      onHover: (h) => {
        if (!h || !this.data || !this.rowAt) return onHover?.(null);
        const r = this.rowAt(h.y);
        if (r < 0) return onHover?.(null);
        const d = ((Math.round(h.day) % NDAYS) + NDAYS) % NDAYS;
        onHover?.({ day: d, y: this.data.yv[r], value: this.data.rows[r * NDAYS + d], units: this.data.units });
      },
    });
  }

  destroy() { this.ro.disconnect(); }
  setState(st) { this.st = { ...st }; this.redraw(); }
  // data: {rows (ny*365), yv (ny, increasing), cmap, vmin, vmax, units, title}
  setData(d) { this.data = d; this.message = ''; this.redraw(); }
  setMessage(m) { this.data = null; this.message = m; this.redraw(); }

  resize() {
    const r = this.el.getBoundingClientRect(), dpr = window.devicePixelRatio || 1;
    this.w = Math.max(100, r.width); this.h = Math.max(60, r.height); this.dpr = dpr;
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.redraw();
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx, dpr = this.dpr;
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    c.clearRect(0, 0, this.w, this.h);
    const ax = this.ax = timeAxis(this.st, this.w, MG);
    const y0 = TOP, y1 = this.h - BOTTOM;
    if (!this.data) {
      this.rowAt = null;
      c.fillStyle = '#888'; c.font = 'italic 13px system-ui, sans-serif'; c.textAlign = 'center';
      c.fillText(this.message || '', this.w / 2, this.h / 2);
      return;
    }
    const { rows, yv, cmap, vmin, vmax, units, title } = this.data;
    const ny = yv.length, rh = (y1 - y0) / ny;
    this.rowAt = (y) => (y < y0 || y > y1 ? -1 : Math.min(ny - 1, Math.floor((y1 - y) / rh)));
    // image at device resolution
    const X0 = Math.round(ax.x0 * dpr), X1 = Math.round((ax.x0 + ax.w) * dpr);
    const Y0 = Math.round(y0 * dpr), Y1 = Math.round(y1 * dpr);
    const img = c.createImageData(X1 - X0, Y1 - Y0), px = img.data;
    const lut = MAPS[cmap] || MAPS.sequential, span = vmax - vmin || 1;
    const dayOf = new Int32Array(X1 - X0);
    for (let X = X0; X < X1; X++) dayOf[X - X0] = ((Math.round(ax.toDay((X + 0.5) / dpr)) % NDAYS) + NDAYS) % NDAYS;
    for (let Y = Y0; Y < Y1; Y++) {
      const r = this.rowAt((Y + 0.5) / dpr);
      if (r < 0) continue;
      for (let X = X0; X < X1; X++) {
        const v = rows[r * NDAYS + dayOf[X - X0]], o = ((Y - Y0) * (X1 - X0) + (X - X0)) * 4;
        if (!(v === v)) { px[o] = px[o + 1] = px[o + 2] = 217; px[o + 3] = 255; continue; }
        let k = Math.round((v - vmin) / span * 255); k = k < 0 ? 0 : k > 255 ? 255 : k;
        px[o] = lut[k * 3]; px[o + 1] = lut[k * 3 + 1]; px[o + 2] = lut[k * 3 + 2]; px[o + 3] = 255;
      }
    }
    c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.putImageData(img, X0, Y0); c.restore();
    drawMonthAxis(c, ax, y0, y1, true, 'rgba(255,255,255,0.35)');
    this.drawInterval(c, ax, y0, y1);
    c.strokeStyle = '#666'; c.lineWidth = 1; c.strokeRect(ax.x0, y0, ax.w, y1 - y0);
    // y axis: label up to ~8 rows evenly
    c.fillStyle = '#333'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'right'; c.textBaseline = 'middle';
    // round-degree ticks placed by interpolating between row centres
    const rowPos = (v) => {
      if (ny === 1) return 0;
      let r = 0; while (r < ny - 2 && yv[r + 1] < v) r++;
      return r + (v - yv[r]) / (yv[r + 1] - yv[r]);
    };
    const ticks = ny === 1 ? [yv[0]] : degreeTicks(yv[0], yv[ny - 1], Math.max(2, Math.min(7, Math.floor((y1 - y0) / 24))));
    for (const t of ticks) {
      const y = y1 - (rowPos(t) + 0.5) * rh;
      if (y < y0 - 1 || y > y1 + 1) continue;
      c.fillText(this.yLabel(t), ax.x0 - 6, y);
      c.fillRect(ax.x0 - 3, y - 0.5, 3, 1);
    }
    // colour bar (vertical, right)
    const bx = ax.x0 + ax.w + 14, bw = 11;
    for (let i = 0; i < Math.ceil(y1 - y0); i++) {
      const k = Math.round((1 - i / (y1 - y0 - 1)) * 255);
      c.fillStyle = `rgb(${lut[k * 3]},${lut[k * 3 + 1]},${lut[k * 3 + 2]})`;
      c.fillRect(bx, y0 + i, bw, 1.5);
    }
    c.strokeStyle = '#444'; c.lineWidth = 0.8; c.strokeRect(bx, y0, bw, y1 - y0);
    c.fillStyle = '#333'; c.textAlign = 'left';
    for (const t of niceTicks(vmin, vmax, 5)) c.fillText(String(+t.toPrecision(4)), bx + bw + 3, y1 - (t - vmin) / span * (y1 - y0));
    c.textBaseline = 'bottom'; c.fillText(units || '', bx - 4, y0 - 3);
    c.font = '600 12px system-ui, sans-serif'; c.textBaseline = 'middle'; c.fillStyle = '#222';
    fitText(c, title || '', ax.x0, TOP / 2, ax.w - 10);
  }

  drawInterval(c, ax, y0, y1) {
    const span = this.st.int[1], start = intervalDays(this.st.int)[0];
    c.strokeStyle = '#fff'; c.lineWidth = 1.5;
    for (const du of ax.copies(start)) {
      for (const x of [ax.toX(du - 0.5), ax.toX(du + span - 0.5)]) {
        c.beginPath(); c.moveTo(x, y0); c.lineTo(x, y1); c.stroke();
      }
    }
    if (this.drag && this.drag.moved) {
      const a = Math.min(this.drag.d0, this.drag.d1), b = Math.max(this.drag.d0, this.drag.d1);
      if (this.drag.zoom) { c.setLineDash([5, 4]); c.strokeStyle = '#000'; c.strokeRect(ax.toX(a), y0, ax.toX(b) - ax.toX(a), y1 - y0); c.setLineDash([]); }
      else { c.fillStyle = 'rgba(255,255,255,0.35)'; c.fillRect(ax.toX(Math.round(a) - 0.5), y0, ax.toX(Math.round(b) + 0.5) - ax.toX(Math.round(a) - 0.5), y1 - y0); }
    }
  }
}
