// Shared periodic time axis for the series and wavelet panels.
// Days are 0..364 (0 = Jan 1); the axis shows an "unwrapped" window
// [z0, z1] that starts at t0 by default and may run past Dec 31.
import { MONTH_STARTS, MONTH_NAMES, NDAYS } from '../state.js';

export const TM = { left: 52, right: 14 };      // horizontal margins shared by both panels

export function timeAxis(st, width, m = TM) {
  const t0 = st.t0 || 0;
  const [z0, z1] = st.tszoom && st.tszoom.length === 2 ? st.tszoom : [t0, t0 + NDAYS];
  const x0 = m.left, w = Math.max(10, width - m.left - m.right);
  const s = w / (z1 - z0);
  return {
    z0, z1, x0, w,
    toX: (du) => x0 + (du - z0) * s,           // unwrapped day -> x
    toDay: (x) => z0 + (x - x0) / s,           // x -> unwrapped day
    // the unwrapped copy of day d (0..364) that is >= z0 - 0.5
    unwrap: (d) => d + NDAYS * Math.ceil((z0 - 0.5 - d) / NDAYS),
    // copies of day d visible in the window
    copies(d) {
      const out = [];
      for (let du = d + NDAYS * Math.floor((z0 - d) / NDAYS) - NDAYS; du <= z1 + NDAYS; du += NDAYS) {
        if (du >= z0 - 1 && du <= z1 + 1) out.push(du);
      }
      return out;
    },
    contains: (x) => x >= x0 && x <= x0 + w,
  };
}

// month ticks: [{x, label, major}]
export function monthTicks(ax) {
  const out = [];
  const k0 = Math.floor(ax.z0 / NDAYS) - 1, k1 = Math.ceil(ax.z1 / NDAYS) + 1;
  for (let k = k0; k <= k1; k++) {
    MONTH_STARTS.forEach((d, m) => {
      const du = d + k * NDAYS;
      if (du >= ax.z0 - 0.01 && du <= ax.z1 + 0.01) out.push({ du, x: ax.toX(du), label: MONTH_NAMES[m], m });
    });
  }
  return out;
}

export function drawMonthAxis(c, ax, yTop, yBottom, labels = true, grid = '#e6e6e6') {
  const ticks = monthTicks(ax);
  c.strokeStyle = grid; c.lineWidth = 1;
  c.beginPath();
  for (const t of ticks) { c.moveTo(t.x, yTop); c.lineTo(t.x, yBottom); }
  c.stroke();
  if (!labels) return;
  c.fillStyle = '#444'; c.font = '11px system-ui, sans-serif'; c.textBaseline = 'top'; c.textAlign = 'left';
  const pxPerMonth = ax.w / ((ax.z1 - ax.z0) / 30.4);
  for (const t of ticks) {
    if (pxPerMonth < 22 && t.m % 3) continue;
    if (t.x > ax.x0 + ax.w - 14) continue;          // no clipped label at the right edge
    c.fillText(pxPerMonth < 32 ? t.label[0] : t.label, t.x + 2, yBottom + 3);
  }
}

// Drag/zoom behaviour common to both panels.
export function bindTimeInteraction(canvas, getAxis, { onInterval, onZoom, onHover, onDrag }) {
  let drag = null;
  const pos = (e) => { const r = canvas.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top]; };
  canvas.addEventListener('pointerdown', (e) => {
    const ax = getAxis(); if (!ax || e.button !== 0) return;
    const [x] = pos(e);
    if (!ax.contains(x)) return;
    canvas.setPointerCapture(e.pointerId);
    drag = { zoom: e.shiftKey, d0: ax.toDay(x), d1: ax.toDay(x), moved: false };
  });
  canvas.addEventListener('pointermove', (e) => {
    const ax = getAxis(); if (!ax) return;
    const [x, y] = pos(e);
    if (drag) {
      drag.d1 = ax.toDay(Math.max(ax.x0, Math.min(ax.x0 + ax.w, x)));
      if (Math.abs(ax.toX(drag.d1) - ax.toX(drag.d0)) > 3) drag.moved = true;
      onDrag?.(drag);
    }
    onHover?.(ax.contains(x) ? { day: ax.toDay(x), x, y } : null);
  });
  canvas.addEventListener('pointerleave', () => onHover?.(null));
  canvas.addEventListener('pointerup', () => {
    const d = drag; drag = null; onDrag?.(null);
    if (!d || !d.moved) return;
    const a = Math.min(d.d0, d.d1), b = Math.max(d.d0, d.d1);
    if (d.zoom) onZoom?.(b - a < 10 ? [(a + b) / 2 - 5, (a + b) / 2 + 5] : [+a.toFixed(2), +b.toFixed(2)]);
    else {
      const start = Math.round(a), end = Math.round(b);
      const span = Math.max(1, end - start + 1);
      const centre = ((Math.round(start + (span - 1) / 2) % NDAYS) + NDAYS) % NDAYS;
      onInterval?.([centre, Math.min(NDAYS, span)]);
    }
  });
  canvas.addEventListener('dblclick', () => onZoom?.(null));
  canvas.addEventListener('wheel', (e) => {
    const ax = getAxis(); if (!ax) return;
    e.preventDefault();
    const [x] = pos(e);
    const c = ax.toDay(x), f = e.deltaY > 0 ? 1.25 : 0.8;
    let z0 = c - (c - ax.z0) * f, z1 = c + (ax.z1 - c) * f;
    if (z1 - z0 >= NDAYS) return onZoom?.(null);
    if (z1 - z0 < 10) return;
    onZoom?.([+z0.toFixed(2), +z1.toFixed(2)]);
  }, { passive: false });
}
