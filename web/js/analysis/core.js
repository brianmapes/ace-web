// The ACE per-series analysis, ported line for line from tools/python/aceprep
// (harmonics.py, wavelet.py, peaks.py, significance.py, survey.py; clean mode).
// The same algorithm made the stored per-pixel survey, so a one-cell box here
// must reproduce that pixel's stored peaks.
import { dftReal, idftSparse } from './fft.js';

export const N = 365;
const M = 4, DJ = 0.125, DT = 1, S0 = 2 * DT;
const FOURIER_FACTOR = 4 * Math.PI / (2 * M + 1);
export const MINPERIOD = 10, MAXPERIOD = 180, LAGWIN = 90, HALF = LAGWIN / 2;
export const MINSIG = 0.80;
const fact = (k) => (k <= 1 ? 1 : k * fact(k - 1));

// ---------------------------------------------------------------- harmonics.py
export function fitHarmonics(y, nharm = 2) {
  const n = y.length, F = dftReal(y);
  const coeffs = [F.re[0] / n, 0, 0, 0, 0];           // [mean, a1, b1, a2, b2], full amplitudes
  for (let k = 1; k <= nharm; k++) { coeffs[2 * k - 1] = 2 * F.re[k] / n; coeffs[2 * k] = -2 * F.im[k] / n; }
  const fit = new Float64Array(n), resid = new Float64Array(n);
  for (let t = 0; t < n; t++) {
    const w = 2 * Math.PI * t / n;
    fit[t] = coeffs[0] + coeffs[1] * Math.cos(w) + coeffs[2] * Math.sin(w)
      + coeffs[3] * Math.cos(2 * w) + coeffs[4] * Math.sin(2 * w);
    resid[t] = y[t] - fit[t];
  }
  return { coeffs, fit, resid };
}

// ---------------------------------------------------------------- wavelet.py
let cache = null;
export function daughters() {
  if (cache) return cache;
  const J = Math.floor(Math.log2(N * DT / S0) / DJ);
  const scale = [], period = [];
  for (let j = 0; j <= J; j++) { scale.push(S0 * 2 ** (j * DJ)); period.push(scale[j] * FOURIER_FACTOR); }
  const k = new Float64Array(N);                           // 2 pi fftfreq(n)
  for (let i = 0; i < N; i++) k[i] = 2 * Math.PI * (i <= (N - 1) / 2 ? i : i - N) / N;
  const norm0 = 2 ** M / Math.sqrt(M * fact(2 * M - 1));
  const psi = scale.map((s) => {
    const p = new Float64Array(N);
    const norm = Math.sqrt(2 * Math.PI * s / DT) * norm0;
    for (let i = 0; i < N; i++) {
      if (k[i] <= 0) continue;
      const sk = s * k[i], expnt = -sk;
      p[i] = expnt > -100 ? norm * sk ** M * Math.exp(expnt) : 0;
    }
    return p;
  });
  const psiAbs2 = psi.map((p) => p.map((v) => v * v));
  const posK = []; for (let i = 0; i < N; i++) if (k[i] > 0) posK.push(i);
  cache = { scale, period, psi, psiAbs2, k, posK };
  return cache;
}

// wave[j] = {re, im} Float32 (complex64 as in the Python survey)
export function transform(resid) {
  const { psi, posK } = daughters();
  let mean = 0; for (const v of resid) mean += v; mean /= resid.length;
  const y = Float64Array.from(resid, (v) => v - mean);
  const F = dftReal(y);
  return psi.map((p) => {
    const re = new Float64Array(N), im = new Float64Array(N);
    for (const i of posK) { re[i] = F.re[i] * p[i]; im[i] = F.im[i] * p[i]; }
    const w = idftSparse(re, im, posK, N);
    return { re: Float32Array.from(w.re), im: Float32Array.from(w.im) };
  });
}

// ---------------------------------------------------------------- peaks.py
// 8-neighbour maxima (>=) of part^2 over (scale, day); day axis wraps, scale axis does not.
export function findPeaks(part, period) {
  const ns = part.length, out = [];
  const pw = part.map((row) => Float32Array.from(row, (v) => Math.fround(v * v)));
  for (let j = 0; j < ns; j++) {
    if (period[j] < MINPERIOD || period[j] > MAXPERIOD) continue;
    for (let d = 0; d < N; d++) {
      const v = pw[j][d];
      let ok = true;
      for (let dj = -1; dj <= 1 && ok; dj++) {
        const jj = j + dj;
        if (jj < 0 || jj >= ns) continue;
        for (let dd = -1; dd <= 1; dd++) {
          if (dj === 0 && dd === 0) continue;
          if (v < pw[jj][(d + dd + N) % N]) { ok = false; break; }
        }
      }
      if (ok) out.push([j, d]);
    }
  }
  return out;
}

// ---------------------------------------------------------------- significance.py
function corr(a, b) {
  let ma = 0, mb = 0; const n = a.length;
  for (let i = 0; i < n; i++) { ma += a[i]; mb += b[i]; }
  ma /= n; mb /= n;
  let sab = 0, saa = 0, sbb = 0;
  for (let i = 0; i < n; i++) { const x = a[i] - ma, y = b[i] - mb; sab += x * y; saa += x * x; sbb += y * y; }
  return sab / Math.sqrt(saa * sbb);
}

export function peakSignificance(resid, day, iscale, amp) {
  const { psiAbs2, k } = daughters();
  const w = 2 * HALF + 1;
  const x0 = new Float64Array(w), x1 = new Float64Array(w), x2 = new Float64Array(w);
  for (let i = 0; i < w; i++) {
    const t = day - HALF + i;
    x0[i] = resid[((t % N) + N) % N]; x1[i] = resid[(((t - 1) % N) + N) % N]; x2[i] = resid[(((t - 2) % N) + N) % N];
  }
  const r1 = corr(x0, x1), r2 = corr(x0, x2);
  const a = Math.min(0.5 * (r1 + Math.sqrt(Math.max(r2, 0))), 0.995);
  const p = psiAbs2[iscale];
  let theor = 0;
  for (let i = 0; i < N; i++) theor += p[i] * (1 - a * a) / (1 - 2 * a * Math.cos(k[i]) + a * a);
  theor /= N;
  let m = 0; for (const v of x0) m += v; m /= w;
  let v2 = 0; for (const v of x0) v2 += (v - m) ** 2;
  theor *= v2 / (w - 1);
  return erf(Math.sqrt(amp * amp / theor / 2));
}

// erf to ~1e-15: Taylor series for |x| < 3, continued fraction for erfc beyond
export function erf(x) {
  if (!(x === x)) return NaN;
  const ax = Math.abs(x);
  let r;
  if (ax < 3) {
    let term = ax, sum = ax, n = 0;
    const x2 = ax * ax;
    while (Math.abs(term) > 1e-17 * Math.abs(sum)) { n++; term *= -x2 / n; sum += term / (2 * n + 1); if (n > 200) break; }
    r = 2 / Math.sqrt(Math.PI) * sum;
  } else {
    // erfc via Lentz continued fraction
    let f = ax, C = ax, D = 0;
    for (let i = 1; i < 300; i++) {
      const an = i / 2;
      D = ax + an * D; D = 1 / D;
      C = ax + an / C;
      const delta = C * D; f *= delta;
      if (Math.abs(delta - 1) < 1e-16) break;
    }
    r = 1 - Math.exp(-ax * ax) / Math.sqrt(Math.PI) / f;
  }
  return x < 0 ? -r : r;
}

// ---------------------------------------------------------------- survey.py (one series)
export function analyze(y, nharm = 2, minsig = MINSIG) {
  const finite = y.every((v) => v === v);
  if (!finite) return { error: 'series has missing values' };
  const { coeffs, fit, resid } = fitHarmonics(y, nharm);
  let m = 0; for (const v of y) m += v; m /= N;
  let sd = 0; for (const v of y) sd += (v - m) ** 2;
  const { period, scale } = daughters();
  if (!(sd > 0)) return { coeffs, fit, resid, wave: null, peaks: [], period, scale };
  const residF = Float64Array.from(resid);
  const wave = transform(residF);
  const peaks = [];
  for (const [kind, key] of [[0, 're'], [1, 'im']]) {
    const part = wave.map((w) => w[key]);
    for (const [j, d] of findPeaks(part, period)) {
      const amp = part[j][d];
      const sig = peakSignificance(residF, d, j, amp);
      if (sig >= minsig) peaks.push({ kind, period: Math.fround(period[j]), iscale: j, day: d, amp, sig });
    }
  }
  peaks.sort((a, b) => a.kind - b.kind || a.period - b.period || a.day - b.day);
  return { coeffs, fit, resid, wave, peaks, period, scale };
}
