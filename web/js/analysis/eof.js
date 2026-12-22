// EOF analysis over a box and a time window: a line-by-line port of
// tools/python/aceprep/box.py (deviations, reduce_cells, eof_modes, box_eof).
//
// Steps:
//  1. field: total, or deviation from the 1- or 2-harmonic fit (stored harm);
//  2. if the box has more than MAX_EOF_CELLS cells, block-average by a factor f
//     in both directions (cos(lat)-weighted, NaN-aware), as IDL regridded;
//  3. window = interval centre +/- 1.5 span (3*span days, at most 365);
//  4. drop blocks with any missing day, remove each block's window mean,
//     weight by sqrt(cos lat);
//  5. eigenvectors of the smaller covariance (space x space or time x time),
//     by cyclic Jacobi rotations (no library);
//  6. PC standardized to unit variance; map = regression of the unweighted
//     anomalies on that PC (field units per standard deviation); sign chosen so
//     the cos(lat)-weighted sum of the map is positive.

export const MAX_EOF_CELLS = 250;
const NDAYS = 365;

// block: Float32Array/Float64Array (nla*nlo*365), cell-major, day fastest.
// harm: Float64Array (5*nla*nlo) for the same cells, or null for the total field.
export function deviations(block, harm, nla, nlo, nharm) {
  const nc = nla * nlo, out = new Float64Array(nc * NDAYS), w = 2 * Math.PI / NDAYS;
  const cs1 = new Float64Array(NDAYS), sn1 = new Float64Array(NDAYS), cs2 = new Float64Array(NDAYS), sn2 = new Float64Array(NDAYS);
  for (let t = 0; t < NDAYS; t++) { cs1[t] = Math.cos(w * t); sn1[t] = Math.sin(w * t); cs2[t] = Math.cos(2 * w * t); sn2[t] = Math.sin(2 * w * t); }
  for (let c = 0; c < nc; c++) {
    const h0 = harm[c], h1 = harm[nc + c], h2 = harm[2 * nc + c], h3 = harm[3 * nc + c], h4 = harm[4 * nc + c];
    for (let t = 0; t < NDAYS; t++) {
      let fit = h0 + h1 * cs1[t] + h2 * sn1[t];
      if (nharm === 2) fit += h3 * cs2[t] + h4 * sn2[t];
      out[c * NDAYS + t] = block[c * NDAYS + t] - fit;
    }
  }
  return out;
}

// latv: latitude (deg) of each box row. Returns {blocks, blat, f, nby, nbx}.
export function reduceCells(block, latv, nla, nlo, maxCells = MAX_EOF_CELLS) {
  let f = 1;
  while (Math.ceil(nla / f) * Math.ceil(nlo / f) > maxCells) f++;
  const nby = Math.ceil(nla / f), nbx = Math.ceil(nlo / f), nb = nby * nbx;
  const cl = latv.map((l) => Math.cos(l * Math.PI / 180));
  const blocks = new Float64Array(nb * NDAYS).fill(NaN), blat = new Float64Array(nb);
  const num = new Float64Array(NDAYS), den = new Float64Array(NDAYS);
  for (let by = 0; by < nby; by++) {
    const r0 = by * f, r1 = Math.min(nla, r0 + f);
    let sw = 0, sl = 0;
    for (let r = r0; r < r1; r++) { sw += cl[r]; sl += cl[r] * latv[r]; }
    for (let bx = 0; bx < nbx; bx++) {
      const c0 = bx * f, c1 = Math.min(nlo, c0 + f);
      num.fill(0); den.fill(0);
      for (let r = r0; r < r1; r++) {
        const w = cl[r];
        for (let q = c0; q < c1; q++) {
          const off = (r * nlo + q) * NDAYS;
          for (let t = 0; t < NDAYS; t++) { const v = block[off + t]; if (v === v) { num[t] += v * w; den[t] += w; } }
        }
      }
      const b = by * nbx + bx;
      for (let t = 0; t < NDAYS; t++) if (den[t] > 0) blocks[b * NDAYS + t] = num[t] / den[t];
      blat[b] = sl / sw;
    }
  }
  return { blocks, blat, f, nby, nbx };
}

// Symmetric eigen-decomposition by cyclic Jacobi. A: Float64Array n*n (destroyed).
// Returns {values (descending), vectors: column k = vectors[i*n + k]}.
export function jacobiEigen(A, n, maxSweeps = 60) {
  const V = new Float64Array(n * n);
  for (let i = 0; i < n; i++) V[i * n + i] = 1;
  for (let sweep = 0; sweep < maxSweeps; sweep++) {
    let off = 0, diag = 0;
    for (let i = 0; i < n; i++) { diag += A[i * n + i] * A[i * n + i]; for (let j = i + 1; j < n; j++) off += A[i * n + j] * A[i * n + j]; }
    if (off <= 1e-30 * diag || off === 0) break;
    for (let p = 0; p < n - 1; p++) {
      for (let q = p + 1; q < n; q++) {
        const apq = A[p * n + q];
        if (Math.abs(apq) < 1e-300) continue;
        const app = A[p * n + p], aqq = A[q * n + q];
        const theta = (aqq - app) / (2 * apq);
        const t = Math.sign(theta || 1) / (Math.abs(theta) + Math.sqrt(theta * theta + 1));
        const c = 1 / Math.sqrt(t * t + 1), s = t * c;
        for (let k = 0; k < n; k++) {           // columns p, q
          const akp = A[k * n + p], akq = A[k * n + q];
          A[k * n + p] = c * akp - s * akq; A[k * n + q] = s * akp + c * akq;
        }
        for (let k = 0; k < n; k++) {           // rows p, q
          const apk = A[p * n + k], aqk = A[q * n + k];
          A[p * n + k] = c * apk - s * aqk; A[q * n + k] = s * apk + c * aqk;
        }
        for (let k = 0; k < n; k++) {
          const vkp = V[k * n + p], vkq = V[k * n + q];
          V[k * n + p] = c * vkp - s * vkq; V[k * n + q] = s * vkp + c * vkq;
        }
      }
    }
  }
  const order = Array.from({ length: n }, (_, i) => i).sort((a, b) => A[b * n + b] - A[a * n + a]);
  const values = new Float64Array(n), vectors = new Float64Array(n * n);
  order.forEach((o, k) => { values[k] = A[o * n + o]; for (let i = 0; i < n; i++) vectors[i * n + k] = V[i * n + o]; });
  return { values, vectors };
}

// blocks: (nb*365) field; days: window day indices; blat: block latitudes.
// Returns {modes: [{frac, pc, map}], keep: Uint8Array(nb), nt}.
export function eofModes(blocks, blat, days, nmodes = 3) {
  const nb = blat.length, nt = days.length;
  const keep = new Uint8Array(nb), idx = [];
  for (let b = 0; b < nb; b++) {
    let ok = true;
    for (const d of days) if (!(blocks[b * NDAYS + d] === blocks[b * NDAYS + d])) { ok = false; break; }
    if (ok) { keep[b] = 1; idx.push(b); }
  }
  const nc = idx.length;
  if (nc === 0) throw new Error('no grid cell in the box has data for every day of the window');
  if (nt < 3) throw new Error('the EOF window is too short');
  const Z = new Float64Array(nc * nt), Zw = new Float64Array(nc * nt), cl = new Float64Array(nc);
  idx.forEach((b, c) => {
    let m = 0;
    for (let t = 0; t < nt; t++) m += blocks[b * NDAYS + days[t]];
    m /= nt;
    cl[c] = Math.cos(blat[b] * Math.PI / 180);
    const sw = Math.sqrt(cl[c]);
    for (let t = 0; t < nt; t++) { const z = blocks[b * NDAYS + days[t]] - m; Z[c * nt + t] = z; Zw[c * nt + t] = z * sw; }
  });
  const space = nc <= nt, n = space ? nc : nt, C = new Float64Array(n * n);
  if (space) {
    for (let i = 0; i < nc; i++) for (let j = i; j < nc; j++) {
      let s = 0; for (let t = 0; t < nt; t++) s += Zw[i * nt + t] * Zw[j * nt + t];
      C[i * n + j] = C[j * n + i] = s / (nt - 1);
    }
  } else {
    for (let a = 0; a < nt; a++) for (let b = a; b < nt; b++) {
      let s = 0; for (let c = 0; c < nc; c++) s += Zw[c * nt + a] * Zw[c * nt + b];
      C[a * n + b] = C[b * n + a] = s / (nt - 1);
    }
  }
  let total = 0; for (let i = 0; i < n; i++) total += C[i * n + i];
  const { values, vectors } = jacobiEigen(C, n);
  const modes = [];
  for (let k = 0; k < Math.min(nmodes, nc, nt); k++) {
    const e = new Float64Array(nc);                // spatial pattern (unit length)
    if (space) for (let c = 0; c < nc; c++) e[c] = vectors[c * n + k];
    else {
      let norm = 0;
      for (let c = 0; c < nc; c++) { let s = 0; for (let t = 0; t < nt; t++) s += Zw[c * nt + t] * vectors[t * n + k]; e[c] = s; norm += s * s; }
      norm = Math.sqrt(norm) || 1e-300;
      for (let c = 0; c < nc; c++) e[c] /= norm;
    }
    const pc = new Float64Array(nt);
    for (let t = 0; t < nt; t++) { let s = 0; for (let c = 0; c < nc; c++) s += e[c] * Zw[c * nt + t]; pc[t] = s; }
    let mu = 0; for (const v of pc) mu += v; mu /= nt;
    let sd = 0; for (const v of pc) sd += (v - mu) ** 2; sd = Math.sqrt(sd / (nt - 1));
    for (let t = 0; t < nt; t++) pc[t] = sd > 0 ? pc[t] / sd : 0;
    const map = new Float64Array(nb).fill(NaN);
    let sgn = 0;
    idx.forEach((b, c) => { let s = 0; for (let t = 0; t < nt; t++) s += Z[c * nt + t] * pc[t]; map[b] = s / (nt - 1); sgn += map[b] * cl[c]; });
    if (sgn < 0) { for (let b = 0; b < nb; b++) map[b] = -map[b]; for (let t = 0; t < nt; t++) pc[t] = -pc[t]; }
    modes.push({ frac: total > 0 ? values[k] / total : 0, pc, map });
  }
  return { modes, keep, nt };
}

export function windowDays([centre, span]) {
  const n = Math.max(1, Math.min(NDAYS, Math.round(3 * span)));
  const start = Math.round(centre - (n - 1) / 2);
  return Array.from({ length: n }, (_, i) => (((start + i) % NDAYS) + NDAYS) % NDAYS);
}
