// Draw text that fits in maxW: first by shrinking the font (down to 70%),
// then by truncating with an ellipsis (canvas maxWidth would squash the
// glyphs instead). Returns the width drawn.
export function fitText(c, text, x, y, maxW) {
  text = String(text ?? '');
  if (maxW <= 8) return 0;
  const font = c.font, m = /(\d+(?:\.\d+)?)px/.exec(font);
  let w = c.measureText(text).width;
  if (w > maxW && m) {
    const size = +m[1], s = Math.max(0.7, maxW / w);
    c.font = font.replace(m[0], `${(size * s).toFixed(2)}px`);
    w = c.measureText(text).width;
  }
  let t = text;
  if (w > maxW) {
    let lo = 0, hi = text.length;
    while (hi - lo > 1) { const k = (lo + hi) >> 1; if (c.measureText(text.slice(0, k) + '…').width <= maxW) lo = k; else hi = k; }
    t = text.slice(0, lo).trimEnd() + '…';
    w = c.measureText(t).width;
  }
  c.fillText(t, x, y);
  c.font = font;
  return w;
}
