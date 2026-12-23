// Small statistics helpers for the Interannual tab: one-sample t-test and sign test.

// log Gamma (Lanczos), for the incomplete beta function
function gammaln(x) {
  const c = [76.18009172947146, -86.50532032941677, 24.01409824083091,
    -1.231739572450155, 0.1208650973866179e-2, -0.5395239384953e-5];
  let y = x, tmp = x + 5.5, ser = 1.000000000190015;
  tmp -= (x + 0.5) * Math.log(tmp);
  for (const k of c) ser += k / ++y;
  return -tmp + Math.log(2.5066282746310005 * ser / x);
}

// continued fraction for the incomplete beta function (Numerical Recipes betacf)
function betacf(a, b, x) {
  const EPS = 3e-14, FPMIN = 1e-300;
  let qab = a + b, qap = a + 1, qam = a - 1, c = 1, d = 1 - qab * x / qap;
  if (Math.abs(d) < FPMIN) d = FPMIN;
  d = 1 / d; let h = d;
  for (let m = 1; m <= 300; m++) {
    const m2 = 2 * m;
    let aa = m * (b - m) * x / ((qam + m2) * (a + m2));
    d = 1 + aa * d; if (Math.abs(d) < FPMIN) d = FPMIN;
    c = 1 + aa / c; if (Math.abs(c) < FPMIN) c = FPMIN;
    d = 1 / d; h *= d * c;
    aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2));
    d = 1 + aa * d; if (Math.abs(d) < FPMIN) d = FPMIN;
    c = 1 + aa / c; if (Math.abs(c) < FPMIN) c = FPMIN;
    d = 1 / d; const del = d * c; h *= del;
    if (Math.abs(del - 1) < EPS) break;
  }
  return h;
}

// regularized incomplete beta I_x(a, b)
export function betai(a, b, x) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  const bt = Math.exp(gammaln(a + b) - gammaln(a) - gammaln(b) + a * Math.log(x) + b * Math.log(1 - x));
  return x < (a + 1) / (a + b + 2) ? bt * betacf(a, b, x) / a : 1 - bt * betacf(b, a, 1 - x) / b;
}

// two-sided p-value of Student's t with df degrees of freedom
export function tPValue(t, df) {
  if (!(df > 0) || !(t === t)) return NaN;
  return betai(df / 2, 0.5, df / (df + t * t));
}

// one-sample t-test of mean = 0 over the finite values; also the sign count
export function oneSampleT(values) {
  const v = values.filter((x) => x === x);
  const n = v.length;
  if (n < 2) return { n, mean: n ? v[0] : NaN, sd: NaN, t: NaN, p: NaN, npos: v.filter((x) => x > 0).length };
  const mean = v.reduce((a, b) => a + b, 0) / n;
  const sd = Math.sqrt(v.reduce((a, b) => a + (b - mean) ** 2, 0) / (n - 1));
  const t = sd > 0 ? mean / (sd / Math.sqrt(n)) : NaN;
  const npos = v.filter((x) => x > 0).length, nneg = v.filter((x) => x < 0).length;
  return { n, mean, sd, t, p: tPValue(t, n - 1), npos, nneg, pSign: signTestP(npos, npos + nneg) };
}

// two-sided exact sign test: P(|k - n/2| >= |npos - n/2|) for k ~ Binomial(n, 1/2)
export function signTestP(npos, n) {
  if (!n) return NaN;
  const lnC = (k) => gammaln(n + 1) - gammaln(k + 1) - gammaln(n - k + 1);
  const dev = Math.abs(npos - n / 2);
  let p = 0;
  for (let k = 0; k <= n; k++) if (Math.abs(k - n / 2) >= dev - 1e-9) p += Math.exp(lnC(k) - n * Math.LN2);
  return Math.min(1, p);
}

// centred running mean of width w (odd), NaN-aware, over a continuous series
export function runningMean(x, w) {
  if (!(w > 1)) return Float64Array.from(x);
  const n = x.length, h = Math.floor(w / 2), out = new Float64Array(n);
  const cs = new Float64Array(n + 1), cn = new Float64Array(n + 1);
  for (let i = 0; i < n; i++) { const v = x[i]; cs[i + 1] = cs[i] + (v === v ? v : 0); cn[i + 1] = cn[i] + (v === v ? 1 : 0); }
  for (let i = 0; i < n; i++) {
    const a = Math.max(0, i - h), b = Math.min(n, i + h + 1), c = cn[b] - cn[a];
    out[i] = c > 0 && x[i] === x[i] ? (cs[b] - cs[a]) / c : NaN;
  }
  return out;
}
