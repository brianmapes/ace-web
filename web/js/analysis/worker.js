// Web Worker: runs the box analysis off the main thread so dragging stays smooth.
import { analyze } from './core.js';
import { deviations, reduceCells, eofModes, windowDays } from './eof.js';

// EOF job: {block, harm|null, latv, nla, nlo, nharm, int}
function eofJob(m) {
  const field = m.harm ? deviations(m.block, m.harm, m.nla, m.nlo, m.nharm) : m.block;
  const red = reduceCells(field, m.latv, m.nla, m.nlo);
  const days = windowDays(m.int);
  const r = eofModes(red.blocks, red.blat, days, 3);
  return { ...r, days, f: red.f, nby: red.nby, nbx: red.nbx, blat: red.blat };
}

self.onmessage = (e) => {
  const { id, series, nharm } = e.data;
  if (e.data.job === 'eof') {
    try { self.postMessage({ id, ...eofJob(e.data) }); } catch (err) { self.postMessage({ id, error: String(err.message || err) }); }
    return;
  }
  try {
    const r = analyze(Float64Array.from(series), nharm);
    // flatten the wavelet into transferable arrays
    let re = null, im = null;
    if (r.wave) {
      const ns = r.wave.length, n = series.length;
      re = new Float32Array(ns * n); im = new Float32Array(ns * n);
      r.wave.forEach((w, j) => { re.set(w.re, j * n); im.set(w.im, j * n); });
    }
    const out = { id, coeffs: r.coeffs, fit: r.fit, resid: r.resid, peaks: r.peaks, period: r.period,
      scale: r.scale, waveRe: re, waveIm: im, error: r.error };
    self.postMessage(out, [re?.buffer, im?.buffer, r.fit?.buffer, r.resid?.buffer].filter(Boolean));
  } catch (err) {
    self.postMessage({ id, error: String(err) });
  }
};
