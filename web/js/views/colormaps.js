// Colour maps as 256-entry RGB tables built from control points.
// sequential: viridis-like; diverging: blue-white-red (centred); cyclic: for dates/phases.
function build(stops) {
  const lut = new Uint8ClampedArray(256 * 3);
  for (let i = 0; i < 256; i++) {
    const t = i / 255 * (stops.length - 1);
    const k = Math.min(stops.length - 2, Math.floor(t)), f = t - k;
    for (let c = 0; c < 3; c++) lut[i * 3 + c] = stops[k][c] * (1 - f) + stops[k + 1][c] * f;
  }
  return lut;
}

export const MAPS = {
  sequential: build([[68, 1, 84], [72, 40, 120], [62, 74, 137], [49, 104, 142], [38, 130, 142],
    [31, 158, 137], [53, 183, 121], [109, 205, 89], [180, 222, 44], [253, 231, 37]]),
  diverging: build([[5, 48, 97], [33, 102, 172], [67, 147, 195], [146, 197, 222], [209, 229, 240],
    [247, 247, 247], [253, 219, 199], [244, 165, 130], [214, 96, 77], [178, 24, 43], [103, 0, 31]]),
  cyclic: build([[226, 217, 226], [158, 188, 219], [102, 136, 198], [94, 71, 165], [80, 21, 104],
    [117, 28, 85], [168, 64, 74], [204, 125, 88], [223, 182, 152], [226, 217, 226]]),
  // date hue for onset maps (perceptually ordered, non-cyclic)
  dates: build([[48, 18, 59], [65, 69, 171], [57, 126, 238], [28, 182, 207], [42, 223, 140],
    [138, 247, 71], [210, 233, 53], [254, 189, 43], [244, 119, 26], [203, 54, 5], [122, 4, 3]]),
};

// value -> [r, g, b]; NaN -> null
export function colorFn(name, vmin, vmax) {
  const lut = MAPS[name] || MAPS.sequential;
  const span = vmax - vmin || 1;
  return (v) => {
    if (!(v === v)) return null;
    let i = Math.round((v - vmin) / span * 255);
    i = i < 0 ? 0 : i > 255 ? 255 : i;
    return [lut[i * 3], lut[i * 3 + 1], lut[i * 3 + 2]];
  };
}

// robust range: [p2, p98] of finite values
export function robustRange(arr, lo = 0.02, hi = 0.98) {
  const v = [];
  for (const x of arr) if (x === x) v.push(x);
  if (!v.length) return [0, 1];
  v.sort((a, b) => a - b);
  const q = (p) => v[Math.min(v.length - 1, Math.max(0, Math.round(p * (v.length - 1))))];
  let a = q(lo), b = q(hi);
  if (a === b) { a -= 0.5; b += 0.5; }
  return [a, b];
}

// ticks for degree axes: steps of 1, 2, 5, 10, 15, 30, 45, 60, 90
export function degreeTicks(a, b, n = 6) {
  const step0 = (b - a) / n;
  const step = [1, 2, 5, 10, 15, 30, 45, 60, 90].find((s) => s >= step0) || 90;
  const out = [];
  for (let t = Math.ceil(a / step - 1e-9) * step; t <= b + 1e-9; t += step) out.push(t);
  return out;
}

// "nice" tick values covering [a, b]
export function niceTicks(a, b, n = 5) {
  const span = b - a;
  if (!(span > 0)) return [a];
  const step0 = span / n, mag = 10 ** Math.floor(Math.log10(step0));
  const step = [1, 2, 2.5, 5, 10].map((m) => m * mag).find((s) => s >= step0) || mag * 10;
  const out = [];
  for (let t = Math.ceil(a / step - 1e-9) * step; t <= b + 1e-9 * step; t += step) out.push(+t.toPrecision(12));
  return out;
}
