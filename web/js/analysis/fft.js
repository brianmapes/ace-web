// Discrete Fourier transforms for one 365-day series (any n), with cached
// twiddle tables. O(n^2) but n = 365 makes that ~0.1 M operations per call.
const tables = new Map();
function twiddle(n) {
  let t = tables.get(n);
  if (!t) {
    const c = new Float64Array(n), s = new Float64Array(n);
    for (let k = 0; k < n; k++) { c[k] = Math.cos(2 * Math.PI * k / n); s[k] = Math.sin(2 * Math.PI * k / n); }
    t = { c, s };
    tables.set(n, t);
  }
  return t;
}

// forward: X_k = sum_t x_t exp(-2 pi i k t / n)   (numpy.fft.fft, unnormalized)
export function dftReal(x) {
  const n = x.length, { c, s } = twiddle(n);
  const re = new Float64Array(n), im = new Float64Array(n);
  for (let k = 0; k < n; k++) {
    let sr = 0, si = 0, idx = 0;
    for (let t = 0; t < n; t++) {
      sr += x[t] * c[idx]; si -= x[t] * s[idx];
      idx += k; if (idx >= n) idx -= n;
    }
    re[k] = sr; im[k] = si;
  }
  return { re, im };
}

// inverse: x_t = (1/n) sum_k X_k exp(+2 pi i k t / n)   (numpy.fft.ifft)
// Only bins listed in `ks` are non-zero (lets the wavelet skip the zero half).
export function idftSparse(re, im, ks, n) {
  const { c, s } = twiddle(n);
  const outRe = new Float64Array(n), outIm = new Float64Array(n);
  for (let t = 0; t < n; t++) {
    let sr = 0, si = 0;
    for (const k of ks) {
      const idx = (k * t) % n;
      sr += re[k] * c[idx] - im[k] * s[idx];
      si += re[k] * s[idx] + im[k] * c[idx];
    }
    outRe[t] = sr / n; outIm[t] = si / n;
  }
  return { re: outRe, im: outIm };
}
