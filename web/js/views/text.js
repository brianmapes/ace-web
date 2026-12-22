// Draw text that fits in maxW by truncating with an ellipsis (canvas maxWidth
// would squash the glyphs instead). Returns the width drawn.
export function fitText(c, text, x, y, maxW) {
  text = String(text ?? '');
  if (maxW <= 8) return 0;
  if (c.measureText(text).width <= maxW) { c.fillText(text, x, y); return c.measureText(text).width; }
  let lo = 0, hi = text.length;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (c.measureText(text.slice(0, m) + '…').width <= maxW) lo = m; else hi = m; }
  const t = text.slice(0, lo).trimEnd() + '…';
  c.fillText(t, x, y);
  return c.measureText(t).width;
}
