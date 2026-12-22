// Map panel: pixel image of a field in lat-lon or polar projection, with
// coastlines, graticule, colour bar, box rubber-banding, zoom and hover readout.
import { makeProjection } from './projection.js';
import { fitText } from './text.js';
import { MAPS, niceTicks, degreeTicks } from './colormaps.js';
import { dayLabel } from '../state.js';

const M = { left: 46, right: 12, top: 24, bottom: 58 };   // plot margins (CSS px)
const MIN_ZOOM_DEG = 5;

export class MapView {
  constructor(container, { onBox, onZoom, onHover }) {
    this.el = container;
    this.canvas = document.createElement('canvas');
    this.canvas.className = 'mapcanvas';
    this.canvas.tabIndex = 0;
    this.canvas.setAttribute('role', 'img');
    container.appendChild(this.canvas);
    this.ctx = this.canvas.getContext('2d');
    this.cb = { onBox, onZoom, onHover };
    this.data = null; this.st = null; this.coast = null;
    this.image = null;            // offscreen canvas with the rendered field
    this.drag = null;
    new ResizeObserver(() => this.resize()).observe(container);
    this.bind();
  }

  setCoast(lines) { this.coast = lines; this.redraw(); }

  // data: {ds, field, cmap, vmin, vmax, title, units}
  setData(data) {
    this.data = data; this.image = null;
    this.canvas.setAttribute('aria-label', `Map: ${data.title || ''}. Arrow keys move the box, shift+arrows resize it, plus and minus zoom.`);
    this.redraw();
  }
  setState(st) {
    const keys = ['proj', 'lonc', 'mapzoom', 'pedge'];
    const viewChanged = !this.st || keys.some((k) => JSON.stringify(this.st[k]) !== JSON.stringify(st[k]));
    this.st = { ...st };
    if (viewChanged) this.image = null;
    this.redraw();
  }

  resize() {
    const r = this.el.getBoundingClientRect();
    const dpr = window.devicePixelRatio || 1;
    this.w = Math.max(100, r.width); this.h = Math.max(100, r.height);
    this.canvas.width = Math.round(this.w * dpr); this.canvas.height = Math.round(this.h * dpr);
    this.canvas.style.width = this.w + 'px'; this.canvas.style.height = this.h + 'px';
    this.dpr = dpr;
    this.image = null;
    this.redraw();
  }

  proj() {
    return makeProjection(this.st, { x0: M.left, y0: M.top, w: this.w - M.left - M.right, h: this.h - M.top - (this.data?.kind2d ? 72 : M.bottom) });
  }

  // ---------------------------------------------------------------- render
  renderImage(P) {
    const { ds } = this.data;
    const dpr = this.dpr, W = Math.round(this.w * dpr), H = Math.round(this.h * dpr);
    const off = document.createElement('canvas');
    off.width = W; off.height = H;
    const octx = off.getContext('2d');
    const img = octx.createImageData(W, H);
    const px = img.data, nlon = ds.nlon;
    const put = this.data.kind2d ? put2d(px, this.data) : put1d(px, this.data);
    const f = P.frame;
    const X0 = Math.max(0, Math.floor(f.x0 * dpr)), X1 = Math.min(W, Math.ceil((f.x0 + f.w) * dpr));
    const Y0 = Math.max(0, Math.floor(f.y0 * dpr)), Y1 = Math.min(H, Math.ceil((f.y0 + f.h) * dpr));
    if (P.kind === 'll') {
      const colIdx = new Int32Array(X1 - X0), rowIdx = new Int32Array(Y1 - Y0);
      for (let X = X0; X < X1; X++) colIdx[X - X0] = ds.lonIndex(P.lonAt((X + 0.5) / dpr));
      for (let Y = Y0; Y < Y1; Y++) {
        const ll = P.inverse(f.x0 + 1, (Y + 0.5) / dpr);
        rowIdx[Y - Y0] = ll ? ds.latIndex(ll[0]) : -1;
      }
      for (let Y = Y0; Y < Y1; Y++) {
        const j = rowIdx[Y - Y0];
        if (j < 0) continue;
        for (let X = X0; X < X1; X++) {
          const i = colIdx[X - X0];
          if (i >= 0) put((Y * W + X) * 4, j * nlon + i);
        }
      }
    } else {
      for (let Y = Y0; Y < Y1; Y++) {
        for (let X = X0; X < X1; X++) {
          const ll = P.inverse((X + 0.5) / dpr, (Y + 0.5) / dpr);
          if (!ll) continue;
          const j = ds.latIndex(ll[0]), i = ds.lonIndex(ll[1]);
          if (j >= 0 && i >= 0) put((Y * W + X) * 4, j * nlon + i);
        }
      }
    }
    octx.putImageData(img, 0, 0);
    return off;
  }

  redraw() {
    if (!this.st || !this.w) return;
    const c = this.ctx, dpr = this.dpr;
    c.setTransform(1, 0, 0, 1, 0, 0);
    c.clearRect(0, 0, this.canvas.width, this.canvas.height);
    c.setTransform(dpr, 0, 0, dpr, 0, 0);
    const P = this.proj();
    this.P = P;
    // frame background (missing data shows as light grey)
    c.fillStyle = '#d9d9d9';
    framePath(c, P); c.fill();
    if (this.data) {
      if (!this.image) this.image = this.renderImage(P);
      c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.drawImage(this.image, 0, 0); c.restore();
    }
    c.save(); framePath(c, P); c.clip();
    this.drawGraticule(c, P);
    this.drawCoast(c, P);
    if (this.st.box) this.drawBox(c, P, this.st.box, '#000', 2.5, '#fff');
    if (this.drag && this.drag.moved) this.drawRubber(c, P);
    c.restore();
    c.strokeStyle = '#444'; c.lineWidth = 1; framePath(c, P); c.stroke();
    this.drawAxes(c, P);
    if (this.data) { this.drawTitle(c); this.drawColorbar(c); }
  }

  drawTitle(c) {
    c.fillStyle = '#222'; c.font = '600 13px system-ui, sans-serif'; c.textAlign = 'left'; c.textBaseline = 'middle';
    fitText(c, this.data.title || '', M.left, M.top / 2 + 1, this.w - M.left - M.right);
  }

  drawColorbar(c) {
    if (this.data.kind2d) return this.drawLegend2d(c);
    const { cmap, vmin, vmax, units } = this.data;
    const lut = MAPS[cmap] || MAPS.sequential;
    const x0 = M.left + 20, w = Math.max(60, this.w - M.left - M.right - 40), y0 = this.h - 34, h = 11;
    for (let i = 0; i < w; i++) {
      const k = Math.round(i / (w - 1) * 255);
      c.fillStyle = `rgb(${lut[k * 3]},${lut[k * 3 + 1]},${lut[k * 3 + 2]})`;
      c.fillRect(x0 + i, y0, 1.5, h);
    }
    c.strokeStyle = '#444'; c.lineWidth = 0.8; c.strokeRect(x0, y0, w, h);
    c.fillStyle = '#222'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'top';
    for (const t of niceTicks(vmin, vmax, 6)) {
      const x = x0 + (t - vmin) / (vmax - vmin) * w;
      c.beginPath(); c.moveTo(x, y0 + h); c.lineTo(x, y0 + h + 3); c.stroke();
      c.fillText(fmtTick(t), x, y0 + h + 4);
    }
    c.textAlign = 'left'; c.textBaseline = 'middle';
    c.fillText(units || '', x0 + w + 4 > this.w - 40 ? x0 : x0 + w + 4, y0 - 7);
  }

  // Date across, amplitude up; the ticks are dates inside the interval.
  drawLegend2d(c) {
    const { days, amax, bg, units2 } = this.data;
    const x0 = M.left + 20, w = Math.max(60, this.w - M.left - M.right - 110), h = 22, y0 = this.h - 45;
    const nx = Math.ceil(w), ny = 8;
    for (let i = 0; i < nx; i++) {
      for (let k = 0; k < ny; k++) {
        const [r, g, b] = color2d(i / (nx - 1), (k + 1) / ny, bg);
        c.fillStyle = `rgb(${r | 0},${g | 0},${b | 0})`;
        c.fillRect(x0 + i, y0 + h - (k + 1) * h / ny, 1.5, h / ny + 0.5);
      }
    }
    c.strokeStyle = '#444'; c.lineWidth = 0.8; c.strokeRect(x0, y0, w, h);
    c.fillStyle = '#222'; c.font = '11px system-ui, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'top';
    const n = days.length, nt = Math.min(5, n);
    for (let q = 0; q < nt; q++) {
      const k = nt === 1 ? 0 : Math.round(q / (nt - 1) * (n - 1));
      const x = x0 + (n === 1 ? 0 : k / (n - 1)) * w;
      c.beginPath(); c.moveTo(x, y0 + h); c.lineTo(x, y0 + h + 3); c.stroke();
      c.fillText(dayLabel(days[k]), x, y0 + h + 4);
    }
    c.textAlign = 'left'; c.textBaseline = 'middle';
    c.fillText('amplitude ↑', x0 + w + 6, y0 + 4);
    c.fillText(`0 – ${fmtTick(+amax.toPrecision(2))}${units2 ? ' ' + units2 : ''}`, x0 + w + 6, y0 + h - 4);
  }

  drawAxes(c, P) {
    c.fillStyle = '#333'; c.font = '11px system-ui, sans-serif';
    if (P.kind !== 'll') return;
    const [la0, la1, lo0, lo1] = P.extent, f = P.frame;
    c.textAlign = 'right'; c.textBaseline = 'middle';
    for (const t of degreeTicks(la0, la1, 6)) {
      const [, y] = P.forward(t, (lo0 + lo1) / 2);
      c.fillText(latLabel(t), f.x0 - 4, y);
    }
    c.textAlign = 'center'; c.textBaseline = 'top';
    for (const t of degreeTicks(lo0, lo1, 7)) {
      const x = f.x0 + (t - lo0) / (lo1 - lo0) * f.w;
      c.fillText(lonLabel(t), x, f.y0 + f.h + 3);
    }
  }

  drawGraticule(c, P) {
    c.strokeStyle = 'rgba(255,255,255,0.45)'; c.lineWidth = 0.7;
    if (P.kind === 'll') {
      const [la0, la1, lo0, lo1] = P.extent;
      c.beginPath();
      for (const t of degreeTicks(la0, la1, 6)) { const [x0, y] = P.forward(t, lo0 + 1e-9); c.moveTo(P.frame.x0, y); c.lineTo(P.frame.x0 + P.frame.w, y); }
      for (const t of degreeTicks(lo0, lo1, 7)) { const x = P.frame.x0 + (t - lo0) / (lo1 - lo0) * P.frame.w; c.moveTo(x, P.frame.y0); c.lineTo(x, P.frame.y0 + P.frame.h); }
      c.stroke();
    } else {
      const sgn = P.kind === 'np' ? 1 : -1;
      c.beginPath();
      for (let lat = 0; lat < 90; lat += 30) {
        for (let lon = 0; lon <= 360; lon += 3) {
          const [x, y] = P.forward(sgn * lat, lon);
          lon ? c.lineTo(x, y) : c.moveTo(x, y);
        }
      }
      for (let lon = 0; lon < 360; lon += 30) {
        const [x0, y0] = P.forward(sgn * 0, lon), [x1, y1] = P.forward(sgn * 90, lon);
        c.moveTo(x0, y0); c.lineTo(x1, y1);
      }
      c.stroke();
      c.fillStyle = 'rgba(0,0,0,0.6)'; c.font = '10px system-ui, sans-serif'; c.textAlign = 'center'; c.textBaseline = 'middle';
      for (let lon = 0; lon < 360; lon += 60) {
        const [x, y] = P.forward(sgn * (this.st.pedge + 4), lon);
        if (P.contains(x, y)) c.fillText(lonLabel(lon), x, y);
      }
    }
  }

  drawCoast(c, P) {
    if (!this.coast) return;
    c.strokeStyle = this.data?.kind2d && this.data.bg === 'black' ? '#bbb' : '#111'; c.lineWidth = 0.9;
    c.beginPath();
    const halfW = P.kind === 'll' ? P.frame.w / 2 : Infinity;
    for (const line of this.coast) {
      let prev = null;
      for (const [lon, lat] of line) {
        const [x, y] = P.forward(lat, lon);
        const ok = P.kind === 'll' || P.inverse(x, y) !== null;
        if (ok && prev && Math.abs(x - prev[0]) < halfW) c.lineTo(x, y);
        else if (ok) c.moveTo(x, y);
        prev = ok ? [x, y] : null;
      }
    }
    c.stroke();
  }

  // box outline; lon range may be unwrapped (lon1 > 360 etc.)
  boxPath(c, P, box) {
    let [la0, la1, lo0, lo1] = box;
    const ds = this.data?.ds;
    const hy = ds ? Math.abs(ds.lat[1] - ds.lat[0]) / 2 : 0, hx = ds ? ds.dlon / 2 : 0;
    la0 = Math.min(box[0], box[1]) - hy; la1 = Math.max(box[0], box[1]) + hy;
    lo0 = Math.min(box[2], box[3]) - hx; lo1 = Math.max(box[2], box[3]) + hx;
    const pts = [];
    const n = Math.max(2, Math.ceil((lo1 - lo0) / 2));
    for (let k = 0; k <= n; k++) pts.push([la0, lo0 + (lo1 - lo0) * k / n]);
    for (let k = 0; k <= n; k++) pts.push([la1, lo1 - (lo1 - lo0) * k / n]);
    pts.push([la0, lo0]);
    let fwd = (lat, lon) => P.forward(lat, lon);
    if (P.kind === 'll') {
      const [, , vlo0, vlo1] = P.extent;
      const shift = 360 * Math.round(((vlo0 + vlo1) / 2 - (lo0 + lo1) / 2) / 360);
      const f = P.frame, s = f.w / (vlo1 - vlo0), la1v = P.extent[1];
      fwd = (lat, lon) => [f.x0 + (lon + shift - vlo0) * s, f.y0 + (la1v - lat) * s];
    }
    c.beginPath();
    pts.forEach(([lat, lon], k) => { const [x, y] = fwd(lat, lon); k ? c.lineTo(x, y) : c.moveTo(x, y); });
    c.closePath();
  }

  drawBox(c, P, box, color, width, halo) {
    if (halo) { c.strokeStyle = halo; c.lineWidth = width + 2; this.boxPath(c, P, box); c.stroke(); }
    c.strokeStyle = color; c.lineWidth = width; this.boxPath(c, P, box); c.stroke();
  }

  drawRubber(c, P) {
    const d = this.drag;
    c.setLineDash([5, 4]);
    if (d.mode === 'zoom') {
      c.strokeStyle = '#000'; c.lineWidth = 1.2;
      if (P.kind === 'll') c.strokeRect(d.x0, d.y0, d.x1 - d.x0, d.y1 - d.y0);
      else { c.beginPath(); c.arc(P.cx, P.cy, Math.hypot(d.x1 - P.cx, d.y1 - P.cy), 0, 2 * Math.PI); c.stroke(); }
    } else {
      const box = this.dragBox(P, d);
      if (box) this.drawBox(c, P, box, '#d40000', 2, '#fff');
    }
    c.setLineDash([]);
  }

  // ---------------------------------------------------------------- interaction
  // lat/lon box (cell centres) from a drag in either projection
  dragBox(P, d) {
    const ds = this.data?.ds;
    if (!ds) return null;
    const a = P.inverse(d.x0, d.y0), b = P.inverse(d.x1, d.y1);
    if (!a || !b) return null;
    let lonA, lonB;
    if (P.kind === 'll') { lonA = P.lonAt(d.x0); lonB = P.lonAt(d.x1); }
    else { lonA = a[1]; lonB = b[1]; lonB = lonA + ((((lonB - lonA) % 360) + 540) % 360 - 180); }
    const snapLat = (v) => ds.lat[Math.max(0, ds.latIndex(Math.max(ds.lat[0], Math.min(ds.lat[ds.nlat - 1], v))))];
    const snapLon = (v) => ds.lon[0] + Math.round((v - ds.lon[0]) / ds.dlon) * ds.dlon;
    const la = [snapLat(a[0]), snapLat(b[0])].sort((x, y) => x - y);
    let lo = [snapLon(lonA), snapLon(lonB)].sort((x, y) => x - y);
    // keep lon0 in [0, 360) and lon1 >= lon0
    const k = Math.floor(lo[0] / 360) * 360;
    lo = [lo[0] - k, lo[1] - k];
    return [la[0], la[1], +lo[0].toFixed(4), +lo[1].toFixed(4)];
  }

  bind() {
    const cv = this.canvas;
    const pos = (e) => { const r = cv.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
    cv.addEventListener('pointerdown', (e) => {
      if (!this.P || e.button !== 0) return;
      const [x, y] = pos(e);
      if (!this.P.contains(x, y)) return;
      cv.setPointerCapture(e.pointerId);
      this.drag = { mode: e.shiftKey ? 'zoom' : 'box', x0: x, y0: y, x1: x, y1: y, moved: false };
    });
    cv.addEventListener('pointermove', (e) => {
      const [x, y] = pos(e);
      if (this.drag) {
        this.drag.x1 = x; this.drag.y1 = y;
        if (Math.hypot(x - this.drag.x0, y - this.drag.y0) > 3) this.drag.moved = true;
        this.redraw();
      }
      this.hover(x, y);
    });
    cv.addEventListener('pointerleave', () => this.cb.onHover?.(null));
    cv.addEventListener('pointerup', (e) => {
      const d = this.drag; this.drag = null;
      if (!d || !this.P) return;
      const P = this.P;
      if (d.mode === 'zoom' && d.moved) this.zoomTo(P, d);
      else if (d.mode === 'box') {
        if (!d.moved) { d.x1 = d.x0; d.y1 = d.y0; }        // click = one-cell box
        const box = this.dragBox(P, d);
        if (box) this.cb.onBox?.(box);
      }
      this.redraw();
    });
    cv.addEventListener('dblclick', () => this.cb.onZoom?.(null));
    cv.addEventListener('keydown', (e) => this.onKey(e));
    cv.addEventListener('wheel', (e) => {
      if (!this.P) return;
      e.preventDefault();
      const [x, y] = pos(e);
      this.wheelZoom(this.P, x, y, e.deltaY > 0 ? 1.25 : 0.8);
    }, { passive: false });
  }

  zoomTo(P, d) {
    if (P.kind === 'll') {
      const a = P.inverse(Math.min(d.x0, d.x1), Math.min(d.y0, d.y1)) || [90, P.extent[2]];
      const b = P.inverse(Math.max(d.x0, d.x1), Math.max(d.y0, d.y1)) || [-90, P.extent[3]];
      let la0 = Math.max(-90, b[0]), la1 = Math.min(90, a[0]);
      let lo0 = P.lonAt(Math.min(d.x0, d.x1)), lo1 = P.lonAt(Math.max(d.x0, d.x1));
      if (la1 - la0 < MIN_ZOOM_DEG) { const m = (la0 + la1) / 2; la0 = m - MIN_ZOOM_DEG / 2; la1 = m + MIN_ZOOM_DEG / 2; }
      if (lo1 - lo0 < MIN_ZOOM_DEG) { const m = (lo0 + lo1) / 2; lo0 = m - MIN_ZOOM_DEG / 2; lo1 = m + MIN_ZOOM_DEG / 2; }
      this.cb.onZoom?.([la0, la1, lo0, lo1].map((v) => +v.toFixed(3)));
    } else {
      const r = Math.hypot(d.x1 - P.cx, d.y1 - P.cy) / P.s;
      this.cb.onZoom?.([+Math.max(0.05, r).toFixed(4)]);
    }
  }

  // Keyboard: arrows move the box one cell, shift+arrows resize it, + - 0 zoom.
  onKey(e) {
    if (!this.P || !this.data || e.metaKey || e.ctrlKey || e.altKey) return;
    const P = this.P;
    if (e.key === '+' || e.key === '=' || e.key === '-' || e.key === '_') {
      const cx = P.kind === 'll' ? P.frame.x0 + P.frame.w / 2 : P.cx, cy = P.kind === 'll' ? P.frame.y0 + P.frame.h / 2 : P.cy;
      this.wheelZoom(P, cx, cy, e.key === '+' || e.key === '=' ? 0.8 : 1.25);
      e.preventDefault(); return;
    }
    if (e.key === '0') { this.cb.onZoom?.(null); e.preventDefault(); return; }
    const dir = { ArrowUp: [1, 0], ArrowDown: [-1, 0], ArrowLeft: [0, -1], ArrowRight: [0, 1] }[e.key];
    if (!dir || !this.st.box) return;
    e.preventDefault();
    const ds = this.data.ds, b = this.st.box;
    let j0 = ds.latIndex(Math.min(b[0], b[1])), j1 = ds.latIndex(Math.max(b[0], b[1]));
    let lo0 = Math.min(b[2], b[3]), lo1 = Math.max(b[2], b[3]);
    if (j0 < 0 || j1 < 0) return;
    const top = ds.nlat - 1, d = ds.dlon;
    if (e.shiftKey) {                       // resize from the north and east edges
      if (dir[0]) j1 = Math.max(j0, Math.min(top, j1 + dir[0]));
      if (dir[1] > 0 && lo1 - lo0 + d < 360) lo1 += d;
      if (dir[1] < 0 && lo1 - d >= lo0 - 1e-9) lo1 -= d;
    } else {
      if (dir[0] > 0 && j1 < top) { j0++; j1++; }
      if (dir[0] < 0 && j0 > 0) { j0--; j1--; }
      lo0 += dir[1] * d; lo1 += dir[1] * d;
    }
    if (lo0 >= 360) { lo0 -= 360; lo1 -= 360; } else if (lo0 < 0) { lo0 += 360; lo1 += 360; }
    this.cb.onBox?.([ds.lat[j0], ds.lat[j1], +lo0.toFixed(4), +lo1.toFixed(4)]);
  }

  wheelZoom(P, x, y, factor) {
    if (P.kind === 'll') {
      const [la0, la1, lo0, lo1] = P.extent;
      const c = P.inverse(x, y);
      if (!c) return;
      const cl = P.lonAt(x);
      let nla0 = c[0] - (c[0] - la0) * factor, nla1 = c[0] + (la1 - c[0]) * factor;
      let nlo0 = cl - (cl - lo0) * factor, nlo1 = cl + (lo1 - cl) * factor;
      if (nla1 - nla0 >= 180 && nlo1 - nlo0 >= 360) return this.cb.onZoom?.(null);
      if (nla1 - nla0 < MIN_ZOOM_DEG || nlo1 - nlo0 < MIN_ZOOM_DEG) return;
      if (nla1 - nla0 > 180) { nla0 = -90; nla1 = 90; }
      if (nla0 < -90) { nla1 += -90 - nla0; nla0 = -90; }
      if (nla1 > 90) { nla0 -= nla1 - 90; nla1 = 90; }
      if (nlo1 - nlo0 > 360) { const m = (nlo0 + nlo1) / 2; nlo0 = m - 180; nlo1 = m + 180; }
      this.cb.onZoom?.([nla0, nla1, nlo0, nlo1].map((v) => +v.toFixed(3)));
    } else {
      const cur = this.st.mapzoom && this.st.mapzoom.length === 1 ? this.st.mapzoom[0] : P.rhoEdge;
      const r = cur * factor;
      this.cb.onZoom?.(r >= P.rhoEdge ? null : [+Math.max(0.05, r).toFixed(4)]);
    }
  }

  hover(x, y) {
    if (!this.P || !this.data) return;
    const ll = this.P.inverse(x, y);
    if (!ll) return this.cb.onHover?.(null);
    const { ds, field } = this.data;
    const j = ds.latIndex(ll[0]), i = ds.lonIndex(ll[1]);
    const p = j * ds.nlon + i;
    if (this.data.hover) return this.cb.onHover?.({ lat: ll[0], lon: ll[1], text: j >= 0 && i >= 0 ? this.data.hover(p) : '' });
    const v = j >= 0 && i >= 0 ? field[p] : NaN;
    this.cb.onHover?.({ lat: ll[0], lon: ll[1], value: v, units: this.data.units });
  }
}

// Per-cell colour writers: put(offset, cellIndex).
function put1d(px, { field, cmap, vmin, vmax }) {
  const lut = MAPS[cmap] || MAPS.sequential, span = vmax - vmin || 1;
  return (o, p) => {
    const v = field[p];
    if (!(v === v)) return;
    let k = Math.round((v - vmin) / span * 255);
    k = k < 0 ? 0 : k > 255 ? 255 : k;
    px[o] = lut[k * 3]; px[o + 1] = lut[k * 3 + 1]; px[o + 2] = lut[k * 3 + 2]; px[o + 3] = 255;
  };
}
// Two-dimensional colour: hue from the date's position in the interval,
// blended from the background toward full colour as amplitude rises to amax.
export function color2d(frac, t, bg) {
  // on black, skip the darkest end of the date scale so early dates stay visible
  const lo = bg === 'black' ? 0.15 : 0;
  const lut = MAPS.dates, k = Math.max(0, Math.min(255, Math.round((lo + (1 - lo) * frac) * 255)));
  const b = bg === 'black' ? 0 : 255;
  return [b + (lut[k * 3] - b) * t, b + (lut[k * 3 + 1] - b) * t, b + (lut[k * 3 + 2] - b) * t];
}
function put2d(px, { field, amp, amax, pos, days, bg, valid }) {
  const nd = Math.max(1, days.length - 1), b = bg === 'black' ? 0 : 255;
  return (o, p) => {
    if (valid && !valid[p]) return;            // missing data stays grey
    const a = amp[p];
    let r = b, g = b, bl = b;
    if (a > 0) [r, g, bl] = color2d(pos[field[p]] / nd, Math.min(1, a / amax), bg);
    px[o] = r; px[o + 1] = g; px[o + 2] = bl; px[o + 3] = 255;
  };
}

function framePath(c, P) {
  c.beginPath();
  if (P.kind === 'll') c.rect(P.frame.x0, P.frame.y0, P.frame.w, P.frame.h);
  else c.arc(P.cx, P.cy, Math.min(P.R, P.rhoEdge * P.s), 0, 2 * Math.PI);
}
export function latLabel(t) { return t === 0 ? 'EQ' : `${Math.abs(t)}°${t > 0 ? 'N' : 'S'}`; }
export function lonLabel(t) {
  const L = +(((t % 360) + 540) % 360 - 180).toFixed(6);
  return L === 0 ? '0°' : Math.abs(L) === 180 ? '180°' : `${Math.abs(L)}°${L > 0 ? 'E' : 'W'}`;
}
function fmtTick(t) { return Math.abs(t) >= 1e5 || (Math.abs(t) < 0.01 && t !== 0) ? t.toExponential(1) : String(+t.toPrecision(4)); }
