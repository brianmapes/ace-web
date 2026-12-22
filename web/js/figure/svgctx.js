// A recording stand-in for CanvasRenderingContext2D that writes SVG.
// It covers the subset of the canvas API the ACE views use, so a view's
// own redraw() produces a vector figure: lines and text stay vector, and
// pixel images (putImageData/drawImage) are embedded as PNG.
//
// Coordinates are emitted in canvas-pixel space with transforms applied,
// exactly as the canvas would rasterise them, so no SVG group transforms
// are needed and the output stays simple for Illustrator and Inkscape.

const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const n = (v) => (Math.abs(v) < 1e-9 ? '0' : String(+v.toFixed(2)));
const mul = (m, [x, y]) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
const compose = (m, k) => [m[0] * k[0] + m[2] * k[1], m[1] * k[0] + m[3] * k[1], m[0] * k[2] + m[2] * k[3],
  m[1] * k[2] + m[3] * k[3], m[0] * k[4] + m[2] * k[5] + m[4], m[1] * k[4] + m[3] * k[5] + m[5]];

// "600 12px system-ui, sans-serif" -> {weight, style, size}
function parseFont(f) {
  const m = /(\d+(?:\.\d+)?)px/.exec(f) || [0, 10];
  return { size: +m[1], weight: /\b(bold|[5-9]00)\b/.test(f) ? 'bold' : 'normal', style: /\bitalic\b/.test(f) ? 'italic' : 'normal' };
}
const FAMILY = 'Helvetica, Arial, sans-serif';

export class SvgContext {
  constructor(width, height) {
    this.width = width; this.height = height;
    this.out = [];
    this.stack = [];
    this.m = [1, 0, 0, 1, 0, 0];
    this.path = '';
    this.clipN = 0; this.openGroups = 0;
    this.fillStyle = '#000'; this.strokeStyle = '#000'; this.lineWidth = 1;
    this.font = '10px sans-serif'; this.textAlign = 'start'; this.textBaseline = 'alphabetic';
    this.lineCap = 'butt'; this.lineJoin = 'miter'; this.globalAlpha = 1;
    this.dash = [];
    const scratch = document.createElement('canvas');
    this.measurer = scratch.getContext('2d');
  }

  // ---- state
  save() {
    this.stack.push({ m: this.m.slice(), groups: this.openGroups, fillStyle: this.fillStyle, strokeStyle: this.strokeStyle,
      lineWidth: this.lineWidth, font: this.font, textAlign: this.textAlign, textBaseline: this.textBaseline,
      dash: this.dash.slice(), lineCap: this.lineCap, lineJoin: this.lineJoin, globalAlpha: this.globalAlpha });
    this.openGroups = 0;
  }
  restore() {
    const s = this.stack.pop();
    if (!s) return;
    for (; this.openGroups > 0; this.openGroups--) this.out.push('</g>');
    this.m = s.m; this.openGroups = s.groups;
    Object.assign(this, { fillStyle: s.fillStyle, strokeStyle: s.strokeStyle, lineWidth: s.lineWidth, font: s.font,
      textAlign: s.textAlign, textBaseline: s.textBaseline, dash: s.dash, lineCap: s.lineCap, lineJoin: s.lineJoin, globalAlpha: s.globalAlpha });
  }
  setTransform(a, b, c, d, e, f) { this.m = [a, b, c, d, e, f]; }
  transform(a, b, c, d, e, f) { this.m = compose(this.m, [a, b, c, d, e, f]); }
  translate(x, y) { this.transform(1, 0, 0, 1, x, y); }
  scale(x, y) { this.transform(x, 0, 0, y, 0, 0); }
  rotate(t) { const c = Math.cos(t), s = Math.sin(t); this.transform(c, s, -s, c, 0, 0); }
  setLineDash(d) { this.dash = d.slice(); }
  getLineDash() { return this.dash.slice(); }
  get scaleFactor() { return Math.sqrt(Math.abs(this.m[0] * this.m[3] - this.m[1] * this.m[2])) || 1; }

  // ---- paths
  beginPath() { this.path = ''; }
  moveTo(x, y) { const [X, Y] = mul(this.m, [x, y]); this.path += `M${n(X)} ${n(Y)}`; }
  lineTo(x, y) { const [X, Y] = mul(this.m, [x, y]); this.path += `L${n(X)} ${n(Y)}`; }
  closePath() { this.path += 'Z'; }
  rect(x, y, w, h) { this.moveTo(x, y); this.lineTo(x + w, y); this.lineTo(x + w, y + h); this.lineTo(x, y + h); this.closePath(); }
  arc(cx, cy, r, a0, a1, ccw = false) {
    const T = 2 * Math.PI;
    let span = a1 - a0;
    if (!ccw) { while (span < 0) span += T; span = Math.min(span, T); } else { while (span > 0) span -= T; span = Math.max(span, -T); }
    const k = Math.max(8, Math.ceil(Math.abs(span) / (Math.PI / 24)));
    for (let i = 0; i <= k; i++) {
      const a = a0 + span * i / k, p = [cx + r * Math.cos(a), cy + r * Math.sin(a)];
      if (i === 0 && !this.path) this.moveTo(...p); else this.lineTo(...p);
    }
  }
  paint(kind) {
    if (!this.path) return '';
    const alpha = this.globalAlpha < 1 ? ` opacity="${n(this.globalAlpha)}"` : '';
    if (kind === 'fill') return `<path d="${this.path}" fill="${esc(this.fillStyle)}" stroke="none"${alpha}/>`;
    const dash = this.dash.length ? ` stroke-dasharray="${this.dash.map((v) => n(v * this.scaleFactor)).join(' ')}"` : '';
    return `<path d="${this.path}" fill="none" stroke="${esc(this.strokeStyle)}" stroke-width="${n(this.lineWidth * this.scaleFactor)}"` +
      ` stroke-linecap="${this.lineCap}" stroke-linejoin="${this.lineJoin}"${dash}${alpha}/>`;
  }
  fill() { this.out.push(this.paint('fill')); }
  stroke() { this.out.push(this.paint('stroke')); }
  clip() {
    const id = `clip${++this.clipN}`;
    this.out.push(`<clipPath id="${id}"><path d="${this.path}"/></clipPath><g clip-path="url(#${id})">`);
    this.openGroups++;
  }
  fillRect(x, y, w, h) { const p = this.path; this.beginPath(); this.rect(x, y, w, h); this.fill(); this.path = p; }
  strokeRect(x, y, w, h) { const p = this.path; this.beginPath(); this.rect(x, y, w, h); this.stroke(); this.path = p; }
  clearRect() { /* figures start from a white background */ }

  // ---- text
  measureText(t) { this.measurer.font = this.font; return this.measurer.measureText(t); }
  fillText(text, x, y) {
    const f = parseFont(this.font), size = f.size * this.scaleFactor;
    const [X, Y] = mul(this.m, [x, y]);
    const anchor = { center: 'middle', right: 'end', end: 'end' }[this.textAlign] || 'start';
    // explicit baseline offsets (Illustrator ignores dominant-baseline)
    const dy = { middle: 0.35, top: 0.8, hanging: 0.8, bottom: -0.22, ideographic: -0.22 }[this.textBaseline] || 0;
    const ang = Math.atan2(this.m[1], this.m[0]) * 180 / Math.PI;
    const rot = Math.abs(ang) > 0.01 ? ` transform="rotate(${n(ang)} ${n(X)} ${n(Y)})"` : '';
    this.out.push(`<text x="${n(X)}" y="${n(Y + dy * size)}" font-family="${FAMILY}" font-size="${n(size)}"` +
      `${f.weight !== 'normal' ? ` font-weight="${f.weight}"` : ''}${f.style !== 'normal' ? ` font-style="${f.style}"` : ''}` +
      ` text-anchor="${anchor}" fill="${esc(this.fillStyle)}"${rot}>${esc(text)}</text>`);
  }
  strokeText() { /* not used for figure text */ }

  // ---- images
  createImageData(w, h) { return this.measurer.createImageData(w, h); }
  putImageData(img, dx, dy) {                 // device pixels, ignores the transform, like canvas
    const c = document.createElement('canvas');
    c.width = img.width; c.height = img.height;
    c.getContext('2d').putImageData(img, 0, 0);
    this.image(c, dx, dy, img.width, img.height);
  }
  drawImage(src, dx, dy, dw, dh) {
    const w = dw ?? src.width, h = dh ?? src.height;
    const [X, Y] = mul(this.m, [dx, dy]);
    this.image(src, X, Y, w * this.scaleFactor, h * this.scaleFactor);
  }
  image(c, x, y, w, h) {
    const t = trimmed(c);
    if (!t) return;                                       // fully transparent
    const sx = w / c.width, sy = h / c.height;
    this.out.push(`<image x="${n(x + t.x * sx)}" y="${n(y + t.y * sy)}" width="${n(t.w * sx)}" height="${n(t.h * sy)}"` +
      ` preserveAspectRatio="none" style="image-rendering:pixelated" href="${t.url}"/>`);
  }

  toSVG() { return this.out.join('\n'); }
}

// crop a canvas to its non-transparent pixels (the map image is mostly empty margin)
function trimmed(c) {
  const g = c.getContext('2d'), { data } = g.getImageData(0, 0, c.width, c.height);
  let x0 = c.width, y0 = c.height, x1 = -1, y1 = -1;
  for (let y = 0; y < c.height; y++) for (let x = 0; x < c.width; x++) {
    if (data[(y * c.width + x) * 4 + 3]) { if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
  }
  if (x1 < 0) return null;
  const w = x1 - x0 + 1, h = y1 - y0 + 1, o = document.createElement('canvas');
  o.width = w; o.height = h;
  o.getContext('2d').drawImage(c, x0, y0, w, h, 0, 0, w, h);
  return { x: x0, y: y0, w, h, url: o.toDataURL('image/png') };
}
